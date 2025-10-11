class PriceUpdateSubscriber
  REDIS_CHANNEL = "crypto_prices"

  def self.start
    new.start
  end

  def initialize
    @redis_subscriber = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
    @redis_writer = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
    @running = false
    @thread = nil
  end

  def start
    return if @running

    @running = true
    Rails.logger.info "Starting Price Update Subscriber"

    @thread = Thread.new do
      begin
        @redis_subscriber.subscribe(REDIS_CHANNEL) do |on|
          on.message do |_channel, message|
            break unless @running
            handle_price_update(message)
          end
        end
      rescue Redis::BaseConnectionError => e
        Rails.logger.error "Redis connection error in price subscriber: #{e.message}"
        # Attempt to reconnect if still running
        if @running
          sleep 5
          retry
        end
      rescue => e
        Rails.logger.error "Price subscriber error: #{e.message}"
        Rails.logger.error e.backtrace.join("\n")
      ensure
        @redis_subscriber.close if @redis_subscriber
        @redis_writer.close if @redis_writer
        Rails.logger.info "Price Update Subscriber stopped"
      end
    end

    @thread.name = "price-subscriber"
  end

  def stop
    return unless @running

    Rails.logger.info "Stopping Price Update Subscriber"
    @running = false

    # Unsubscribe to unblock the thread
    begin
      # Create a new connection to send UNSUBSCRIBE command
      # because the main @redis connection is blocked in subscribe
      Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0")).tap do |r|
        r.publish(REDIS_CHANNEL, JSON.generate({ type: "shutdown" }))
        r.close
      end

      @redis_subscriber.unsubscribe if @redis_subscriber
    rescue => e
      Rails.logger.error "Error during unsubscribe: #{e.message}"
    end

    # Wait for thread to finish with timeout
    @thread&.join(5)
  end

  private

  def handle_price_update(message)
    data = JSON.parse(message)

    # Ignore shutdown signals
    return if data["type"] == "shutdown"

    symbol = data["symbol"]
    price = data["price"]

    return unless symbol && price

    # Cache the price so API requests don't hit Binance
    cache_price(symbol, price, data["timestamp"], data["data"])

    # Broadcast to Action Cable for real-time UI updates
    ActionCable.server.broadcast("prices", {
      symbol: symbol,
      price: price,
      timestamp: data["timestamp"],
      data: data["data"]
    })

    # Check alerts for this price update
    AlertChecker.check(symbol, price)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse price update: #{e.message}"
  rescue => e
    Rails.logger.error "Error handling price update: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")
  end

  def cache_price(symbol, price, timestamp, data)
    # Cache with the same key format that PriceFetcher expects
    # Use separate writer connection - subscriber connection is blocked in SUBSCRIBE mode
    cache_key = "price:#{symbol}"
    cache_data = {
      "price" => price,
      "timestamp" => timestamp,
      "data" => data
    }.to_json

    # Use same TTL as PriceFetcher (60 seconds)
    @redis_writer.setex(cache_key, 60, cache_data)

    # Also cache as stale fallback (1 hour)
    stale_key = "stale_price:#{symbol}"
    @redis_writer.setex(stale_key, 3600, cache_data)
  rescue => e
    Rails.logger.error "Failed to cache price for #{symbol}: #{e.message}"
  end
end
