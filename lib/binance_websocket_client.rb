#!/usr/bin/env ruby

# Binance WebSocket Client
# Manages persistent WebSocket connections to Binance for real-time crypto price updates
# Broadcasts price updates via Redis pub/sub

require "bundler/setup"
require "faye/websocket"
require "eventmachine"
require "redis"
require "json"
require "logger"

class BinanceWebSocketClient
  BINANCE_WS_URL = "wss://stream.binance.com:9443/ws"
  RECONNECT_DELAY = 5 # seconds
  PING_INTERVAL = 30 # seconds
  REDIS_CHANNEL = "crypto_prices"

  attr_reader :logger, :redis, :ws, :subscribed_symbols, :last_prices

  def initialize
    @logger = Logger.new($stdout)
    @logger.level = Logger::INFO
    @redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
    @subscribed_symbols = Set.new
    @last_prices = {}
    @running = false
    @last_ping = Time.now
  end

  def start
    @running = true
    @logger.info "Starting Binance WebSocket Client"
    
    # Load symbols from alerts in database
    load_symbols_from_alerts
    
    # Start EventMachine
    EM.run do
      connect_websocket
      
      # Periodic tasks
      EM.add_periodic_timer(10) { reload_symbols }
      EM.add_periodic_timer(PING_INTERVAL) { send_ping }
      
      # Listen for reload requests from Rails
      start_reload_listener
      
      # Graceful shutdown
      Signal.trap("INT")  { stop }
      Signal.trap("TERM") { stop }
    end
  end

  def stop
    @logger.info "Shutting down Binance WebSocket Client"
    @running = false
    @ws.close if @ws
    EM.stop if EM.reactor_running?
  end

  private

  def connect_websocket
    return unless @running

    # Get all symbols to subscribe
    symbols = @subscribed_symbols.to_a
    
    if symbols.empty?
      @logger.warn "No symbols to subscribe to, will retry in #{RECONNECT_DELAY}s"
      EM.add_timer(RECONNECT_DELAY) { connect_websocket }
      return
    end

    # Build combined stream URL
    streams = symbols.map { |symbol| "#{symbol.downcase}@ticker" }.join("/")
    url = "#{BINANCE_WS_URL}/#{streams}"
    
    @logger.info "Connecting to Binance WebSocket: #{symbols.join(', ')}"
    
    @ws = Faye::WebSocket::Client.new(url)

    @ws.on :open do |event|
      @logger.info "WebSocket connected to Binance"
      publish_status("connected")
    end

    @ws.on :message do |event|
      handle_message(event.data)
    end

    @ws.on :close do |event|
      @logger.warn "WebSocket closed: #{event.code} - #{event.reason}"
      publish_status("disconnected")
      @ws = nil
      
      if @running
        @logger.info "Reconnecting in #{RECONNECT_DELAY}s..."
        EM.add_timer(RECONNECT_DELAY) { connect_websocket }
      end
    end

    @ws.on :error do |event|
      @logger.error "WebSocket error: #{event.message}"
    end
  end

  def handle_message(data)
    begin
      message = JSON.parse(data)
      
      # Binance ticker format
      if message["e"] == "24hrTicker"
        symbol = message["s"]
        price = message["c"].to_f
        
        @last_prices[symbol] = price
        
        # Broadcast price update
        publish_price_update(symbol, price, message)
        
        @logger.debug "#{symbol}: $#{price}"
      end
    rescue JSON::ParserError => e
      @logger.error "Failed to parse message: #{e.message}"
    rescue => e
      @logger.error "Error handling message: #{e.message}"
      @logger.error e.backtrace.join("\n")
    end
  end

  def publish_price_update(symbol, price, full_data)
    payload = {
      symbol: symbol,
      price: price,
      timestamp: Time.now.to_i,
      data: {
        high: full_data["h"]&.to_f,
        low: full_data["l"]&.to_f,
        volume: full_data["v"]&.to_f,
        price_change_percent: full_data["P"]&.to_f
      }
    }.to_json

    @redis.publish(REDIS_CHANNEL, payload)
  rescue => e
    @logger.error "Failed to publish price update: #{e.message}"
  end

  def publish_status(status)
    payload = {
      type: "status",
      status: status,
      timestamp: Time.now.to_i,
      subscribed_symbols: @subscribed_symbols.to_a
    }.to_json

    @redis.publish("#{REDIS_CHANNEL}:status", payload)
  rescue => e
    @logger.error "Failed to publish status: #{e.message}"
  end

  def send_ping
    if @ws && @ws.ready_state == Faye::WebSocket::API::OPEN
      @logger.debug "Sending ping"
      @last_ping = Time.now
    end
    
    # Publish heartbeat to Redis so health check can monitor
    publish_heartbeat
  end

  def publish_heartbeat
    @redis.set("websocket:heartbeat", Time.now.to_i, ex: 120) # Expire in 2 minutes
    @redis.set("websocket:pid", Process.pid, ex: 120)
  rescue => e
    @logger.error "Failed to publish heartbeat: #{e.message}"
  end

  def load_symbols_from_alerts
    begin
      # Require Rails environment to access database
      require_relative "../config/environment"
      
      symbols = Alert.distinct.pluck(:symbol)
      old_count = @subscribed_symbols.size
      @subscribed_symbols = Set.new(symbols)
      
      if @subscribed_symbols.size != old_count
        @logger.info "Loaded #{@subscribed_symbols.size} symbols from database: #{@subscribed_symbols.to_a.join(', ')}"
      end
    rescue => e
      @logger.error "Failed to load symbols from database: #{e.message}"
      # Add default symbols if database is unavailable
      @subscribed_symbols = Set.new(["BTCUSDT", "ETHUSDT", "ADAUSDT"])
    end
  end

  def reload_symbols
    old_symbols = @subscribed_symbols.dup
    load_symbols_from_alerts
    
    # If symbols changed, reconnect websocket
    if old_symbols != @subscribed_symbols
      @logger.info "Symbols changed (#{old_symbols.to_a.join(', ')} → #{@subscribed_symbols.to_a.join(', ')}), reconnecting WebSocket"
      if @ws
        @ws.close
      else
        connect_websocket
      end
    end
  end

  def start_reload_listener
    # Subscribe to reload requests from Rails
    Thread.new do
      reload_redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
      
      reload_redis.subscribe("websocket:reload") do |on|
        on.message do |channel, message|
          @logger.info "Received reload request: #{message}"
          EM.next_tick { reload_symbols }
        end
      end
    rescue => e
      @logger.error "Error in reload listener: #{e.message}"
    end
  end
end

# Run if executed directly
if __FILE__ == $0
  client = BinanceWebSocketClient.new
  client.start
end

