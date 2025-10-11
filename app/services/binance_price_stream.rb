require "json"
require "set"

class BinancePriceStream
  BINANCE_WS_URL = "wss://stream.binance.com:9443/ws"
  RECONNECT_DELAY = 5
  PING_INTERVAL = 30
  SYMBOL_REFRESH_INTERVAL = 30

  def initialize(
    redis_url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"),
    processor: PriceUpdateProcessor.new(redis_url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
  )
    @redis_url = redis_url
    @processor = processor
    @status_redis = Redis.new(url: redis_url)
    @subscribed_symbols = Set.new
    @running = false
    @ws = nil
    @logger = Rails.logger
  end

  def run
    return if @running

    @running = true
    @logger.info "Starting Binance price stream"

    refresh_symbols(initial: true)

    EventMachine.run do
      connect_websocket
      EventMachine.add_periodic_timer(SYMBOL_REFRESH_INTERVAL) { refresh_symbols }
      EventMachine.add_periodic_timer(PING_INTERVAL) { send_ping }
      EventMachine.add_periodic_timer(5) { stop_if_needed }
    end
  ensure
    cleanup
  end

  def stop
    return unless @running

    @logger.info "Stopping Binance price stream"
    @running = false
    @ws&.close
  end

  private

  def stop_if_needed
    return if @running

    EventMachine.stop if EventMachine.reactor_running?
  end

  def connect_websocket
    return unless @running

    if @subscribed_symbols.empty?
      @logger.warn "No symbols to subscribe, retrying in #{RECONNECT_DELAY}s"
      EventMachine.add_timer(RECONNECT_DELAY) { connect_websocket if @running }
      return
    end

    streams = @subscribed_symbols.map { |symbol| "#{symbol.downcase}@ticker" }.join("/")
    url = "#{BINANCE_WS_URL}/#{streams}"

    @logger.info "Connecting to Binance WebSocket for: #{@subscribed_symbols.to_a.join(', ')}"

    @ws = Faye::WebSocket::Client.new(url)

    @ws.on :open do
      @logger.info "WebSocket connected"
      publish_status("connected")
    end

    @ws.on :message do |event|
      handle_message(event.data)
    end

    @ws.on :close do |event|
      @logger.warn "WebSocket closed: #{event.code} - #{event.reason}"
      publish_status("disconnected")
      @ws = nil

      EventMachine.add_timer(RECONNECT_DELAY) { connect_websocket if @running }
    end

    @ws.on :error do |event|
      @logger.error "WebSocket error: #{event.message}"
    end
  end

  def refresh_symbols(initial: false)
    symbols = load_symbols_from_alerts

    if symbols.empty?
      if initial
        @logger.warn "No alert symbols found, defaulting to BTCUSDT"
        symbols = Set.new(["BTCUSDT"])
      else
        @logger.debug "No alert symbols found during refresh"
      end
    end

    return if symbols == @subscribed_symbols

    @logger.info "Updating subscribed symbols to: #{symbols.to_a.join(', ')}"
    @subscribed_symbols = symbols

    # Force reconnect to apply new subscriptions
    @ws&.close
  end

  def load_symbols_from_alerts
    Set.new(Alert.distinct.pluck(:symbol))
  rescue => e
    @logger.error "Failed to load symbols from alerts: #{e.message}"
    @logger.error e.backtrace.join("\n")
    Set.new
  end

  def handle_message(data)
    message = JSON.parse(data)

    return unless message["e"] == "24hrTicker"

    symbol = message["s"]
    price = message["c"]&.to_f

    return unless symbol && price

    payload = {
      high: message["h"]&.to_f,
      low: message["l"]&.to_f,
      volume: message["v"]&.to_f,
      price_change_percent: message["P"]&.to_f
    }

    @processor.process(
      symbol: symbol,
      price: price,
      timestamp: Time.now.to_i,
      data: payload
    )
  rescue JSON::ParserError => e
    @logger.error "Failed to parse WebSocket message: #{e.message}"
  rescue => e
    @logger.error "Error handling WebSocket message: #{e.message}"
    @logger.error e.backtrace.join("\n")
  end

  def send_ping
    publish_heartbeat
    @ws&.ping if @ws&.respond_to?(:ping)
  rescue => e
    @logger.error "Failed to send ping: #{e.message}"
  end

  def publish_status(status)
    payload = {
      type: "status",
      status: status,
      timestamp: Time.now.to_i,
      subscribed_symbols: @subscribed_symbols.to_a
    }.to_json

    @status_redis.set("websocket:status", payload, ex: 120)
  rescue => e
    @logger.error "Failed to publish status: #{e.message}"
  end

  def publish_heartbeat
    @status_redis.set("websocket:heartbeat", Time.now.to_i, ex: 120)
    @status_redis.set("websocket:pid", Process.pid, ex: 120)
  rescue => e
    @logger.error "Failed to publish heartbeat: #{e.message}"
  end

  def cleanup
    @ws&.close
    @processor&.close
    @status_redis&.close
    @running = false
    @logger.info "Binance price stream stopped"
  end
end
