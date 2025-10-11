require 'rails_helper'

RSpec.describe Api::SymbolsController, type: :request do
  describe 'GET /api/symbols' do
    context 'with valid symbols config' do
      it 'returns list of available symbols' do
        # The actual symbols.yml file should exist
        get '/api/symbols'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbols']).to be_an(Array)
        expect(json['symbols']).not_to be_empty
      end

      it 'returns symbols from config file' do
        get '/api/symbols'

        json = JSON.parse(response.body)
        # Should include at least some common symbols
        expect(json['symbols']).to be_an(Array)
      end
    end

    context 'when config file is missing' do
      before do
        allow(YAML).to receive(:load_file).and_raise(Errno::ENOENT)
      end

      it 'returns fallback symbols' do
        get '/api/symbols'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbols']).to eq(%w[BTCUSDT ETHUSDT BNBUSDT ADAUSDT SOLUSDT])
      end
    end

    context 'when config file is invalid' do
      before do
        allow(YAML).to receive(:load_file).and_raise(Psych::SyntaxError.new('', 0, 0, 0, '', ''))
      end

      it 'returns fallback symbols' do
        get '/api/symbols'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbols']).to eq(%w[BTCUSDT ETHUSDT BNBUSDT ADAUSDT SOLUSDT])
      end
    end

    context 'when config file has no available_symbols key' do
      before do
        allow(YAML).to receive(:load_file).and_return({})
      end

      it 'returns empty array' do
        get '/api/symbols'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbols']).to eq([])
      end
    end

    context 'when config file has symbols' do
      before do
        allow(YAML).to receive(:load_file).and_return({
          'available_symbols' => %w[BTCUSDT ETHUSDT]
        })
      end

      it 'returns symbols from config' do
        get '/api/symbols'

        json = JSON.parse(response.body)
        expect(json['symbols']).to eq(%w[BTCUSDT ETHUSDT])
      end
    end
  end
end
