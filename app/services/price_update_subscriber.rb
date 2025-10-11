class PriceUpdateSubscriber
  REDIS_CHANNEL = "crypto_prices"

  def self.start
    new.start
  end

  def initialize
    @redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
  end

  def start
    Rails.logger.info "Starting Price Update Subscriber"

    Thread.new do
      @redis.subscribe(REDIS_CHANNEL) do |on|
        on.message do |channel, message|
          handle_price_update(message)
        end
      end
    rescue => e
      Rails.logger.error "Price subscriber error: #{e.message}"
      # Let it die, will restart with Rails
    end
  end

  private

  def handle_price_update(message)
    data = JSON.parse(message)
    symbol = data['symbol']
    price = data['price']

    return unless symbol && price

    # Broadcast to Action Cable for real-time UI updates
    ActionCable.server.broadcast("prices", {
      symbol: symbol,
      price: price,
      timestamp: data['timestamp'],
      data: data['data']
    })

    # Check alerts for this price update
    AlertChecker.check(symbol, price)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse price update: #{e.message}"
  rescue => e
    Rails.logger.error "Error handling price update: #{e.message}"
  end
end

