module Api
  class PricesController < ApplicationController
    # GET /api/prices
    # Returns current prices for all symbols with active alerts
    def index
      symbols = Alert.distinct.pluck(:symbol)
      fetcher = PriceFetcher.new
      
      prices = fetcher.fetch_many(symbols)

      render json: { prices: prices, count: prices.size }
    rescue => e
      Rails.logger.error "Error fetching prices: #{e.message}"
      render json: { error: 'Failed to fetch prices' }, status: :internal_server_error
    end

    # GET /api/prices/:id
    # Returns current price for a specific symbol (id is the symbol)
    def show
      symbol = params[:id].upcase
      fetcher = PriceFetcher.new
      price_data = fetcher.fetch(symbol)
      
      if price_data
        render json: price_data
      else
        render json: { error: 'Price not found or unavailable' }, status: :not_found
      end
    rescue => e
      Rails.logger.error "Error fetching price for #{symbol}: #{e.message}"
      render json: { error: 'Failed to fetch price' }, status: :internal_server_error
    end
  end
end
