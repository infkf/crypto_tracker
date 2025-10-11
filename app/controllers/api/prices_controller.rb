module Api
  class PricesController < ApplicationController
    before_action :setup_redis

    # GET /api/prices
    # Returns current prices for all symbols with active alerts
    def index
      symbols = Alert.distinct.pluck(:symbol)
      
      prices = symbols.map do |symbol|
        fetch_price(symbol)
      end.compact

      render json: { prices: prices, count: prices.size }
    rescue => e
      Rails.logger.error "Error fetching prices: #{e.message}"
      render json: { error: 'Failed to fetch prices' }, status: :internal_server_error
    end

    # GET /api/prices/:id
    # Returns current price for a specific symbol (id is the symbol)
    def show
      symbol = params[:id].upcase
      price_data = fetch_price(symbol)
      
      if price_data
        render json: price_data
      else
        render json: { error: 'Price not found' }, status: :not_found
      end
    rescue => e
      Rails.logger.error "Error fetching price for #{symbol}: #{e.message}"
      render json: { error: 'Failed to fetch price' }, status: :internal_server_error
    end

    private

    def setup_redis
      @redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
    end

    def fetch_price(symbol)
      # Try to get cached price from Redis
      cached = @redis.get("price:#{symbol}")
      
      if cached
        data = JSON.parse(cached)
        {
          symbol: symbol,
          price: data['price'],
          timestamp: data['timestamp'],
          data: data['data'],
          cached: true
        }
      else
        # Fetch from Binance API if not cached
        fetch_price_from_binance(symbol)
      end
    end

    def fetch_price_from_binance(symbol)
      require 'net/http'
      require 'json'

      uri = URI("https://api.binance.com/api/v3/ticker/price?symbol=#{symbol}")
      response = Net::HTTP.get(uri)
      data = JSON.parse(response)

      {
        symbol: data['symbol'],
        price: data['price'].to_f,
        timestamp: Time.now.to_i,
        cached: false
      }
    rescue => e
      Rails.logger.error "Failed to fetch #{symbol} from Binance: #{e.message}"
      nil
    end
  end
end
