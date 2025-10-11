class PriceUpdateProcessor
  CACHE_KEY_PREFIX = "price:"
  STALE_CACHE_KEY_PREFIX = "stale_price:"
  CACHE_TTL = 60
  STALE_CACHE_TTL = 3600

  def initialize(redis_url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
    @redis = Redis.new(url: redis_url)
  end

  def process(symbol:, price:, timestamp:, data: {})
    return unless symbol && price

    cache_price(symbol, price, timestamp, data)

    ActionCable.server.broadcast(
      "prices",
      symbol: symbol,
      price: price,
      timestamp: timestamp,
      data: data
    )

    AlertChecker.check(symbol, price)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to process price update for #{symbol}: #{e.message}"
  rescue => e
    Rails.logger.error "Error processing price update for #{symbol}: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")
  end

  def close
    @redis&.close
  end

  private

  def cache_price(symbol, price, timestamp, data)
    cache_payload = {
      price: price,
      timestamp: timestamp,
      data: data
    }.to_json

    @redis.setex("#{CACHE_KEY_PREFIX}#{symbol}", CACHE_TTL, cache_payload)
    @redis.setex("#{STALE_CACHE_KEY_PREFIX}#{symbol}", STALE_CACHE_TTL, cache_payload)
  rescue => e
    Rails.logger.error "Failed to cache price for #{symbol}: #{e.message}"
  end
end
