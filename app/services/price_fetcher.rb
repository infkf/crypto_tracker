require 'net/http'
require 'timeout'

class PriceFetcher
  CACHE_KEY_PREFIX = "price:"
  STALE_CACHE_KEY_PREFIX = "stale_price:"
  CACHE_TTL = 60 # seconds
  STALE_CACHE_TTL = 3600 # 1 hour for fallback
  REQUEST_TIMEOUT = 2 # seconds
  
  class BinanceError < StandardError; end
  class TimeoutError < BinanceError; end
  class RateLimitError < BinanceError; end
  
  def initialize
    @redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
  end

  # Fetch price for a single symbol
  def fetch(symbol)
    symbol = symbol.upcase
    
    # Try Redis cache first
    cached = fetch_from_cache(symbol)
    return cached if cached
    
    # Fetch from Binance API with timeout
    fetch_from_binance(symbol)
  rescue TimeoutError, RateLimitError => e
    # On timeout or rate limit, try to return stale cache
    Rails.logger.warn "Binance API error for #{symbol}: #{e.message}, attempting stale cache"
    fetch_stale_cache(symbol)
  rescue BinanceError => e
    Rails.logger.error "Binance API error for #{symbol}: #{e.message}"
    fetch_stale_cache(symbol)
  ensure
    @redis&.close
  end

  # Fetch prices for multiple symbols efficiently
  def fetch_many(symbols)
    symbols.map { |symbol| fetch(symbol) }.compact
  end

  private

  def fetch_from_cache(symbol)
    key = "#{CACHE_KEY_PREFIX}#{symbol}"
    cached = @redis.get(key)
    
    return nil unless cached
    
    data = JSON.parse(cached)
    format_response(symbol, data['price'], data['timestamp'], data['data'], cached: true)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse cached price for #{symbol}: #{e.message}"
    nil
  end

  def fetch_stale_cache(symbol)
    key = "#{STALE_CACHE_KEY_PREFIX}#{symbol}"
    cached = @redis.get(key)
    
    return nil unless cached
    
    data = JSON.parse(cached)
    Rails.logger.info "Returning stale cache for #{symbol}"
    format_response(symbol, data['price'], data['timestamp'], data['data'], cached: true, stale: true)
  rescue JSON::ParserError => e
    Rails.logger.error "Failed to parse stale cache for #{symbol}: #{e.message}"
    nil
  end

  def fetch_from_binance(symbol)
    uri = URI("https://api.binance.com/api/v3/ticker/price?symbol=#{symbol}")
    
    response = nil
    Timeout.timeout(REQUEST_TIMEOUT) do
      response = Net::HTTP.get_response(uri)
    end
    
    handle_response(symbol, response)
  rescue Timeout::Error
    raise TimeoutError, "Request timed out after #{REQUEST_TIMEOUT} seconds"
  rescue SocketError, Net::HTTPError, Errno::ECONNREFUSED => e
    raise BinanceError, "Network error: #{e.message}"
  end

  def handle_response(symbol, response)
    case response.code.to_i
    when 200
      data = JSON.parse(response.body)
      price = data['price'].to_f
      timestamp = Time.current.to_i
      
      # Cache the successful response
      cache_price(symbol, price, timestamp, data)
      
      format_response(symbol, price, timestamp, data, cached: false)
      
    when 429
      raise RateLimitError, "Rate limited by Binance"
      
    when 400..499
      raise BinanceError, "Client error: #{response.code} - #{response.body}"
      
    when 500..599
      raise BinanceError, "Server error: #{response.code}"
      
    else
      raise BinanceError, "Unexpected response: #{response.code}"
    end
  rescue JSON::ParserError => e
    raise BinanceError, "Invalid JSON response: #{e.message}"
  end

  def cache_price(symbol, price, timestamp, data)
    # Cache with short TTL
    fresh_key = "#{CACHE_KEY_PREFIX}#{symbol}"
    @redis.setex(fresh_key, CACHE_TTL, { 
      price: price, 
      timestamp: timestamp, 
      data: data 
    }.to_json)
    
    # Also cache with longer TTL as stale fallback
    stale_key = "#{STALE_CACHE_KEY_PREFIX}#{symbol}"
    @redis.setex(stale_key, STALE_CACHE_TTL, {
      price: price,
      timestamp: timestamp,
      data: data
    }.to_json)
  rescue => e
    Rails.logger.error "Failed to cache price for #{symbol}: #{e.message}"
  end

  def format_response(symbol, price, timestamp, data, cached: false, stale: false)
    {
      symbol: symbol,
      price: price,
      timestamp: timestamp,
      data: data,
      cached: cached,
      stale: stale
    }
  end
end

