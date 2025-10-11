module Api
  class SymbolsController < ApplicationController
    # GET /api/symbols
    # Returns list of available cryptocurrency symbols
    def index
      symbols = load_available_symbols
      render json: { symbols: symbols }
    end

    private

    def load_available_symbols
      config = YAML.load_file(Rails.root.join('config', 'symbols.yml'))
      config['available_symbols'] || []
    rescue => e
      Rails.logger.error "Error loading symbols: #{e.message}"
      # Fallback to basic list if config file is missing
      %w[BTCUSDT ETHUSDT BNBUSDT ADAUSDT SOLUSDT]
    end
  end
end

