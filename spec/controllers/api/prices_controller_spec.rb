require 'rails_helper'

RSpec.describe Api::PricesController, type: :request do
  let(:fetcher) { instance_double(PriceFetcher) }
  let(:redis) { instance_double(Redis) }

  before do
    allow(PriceFetcher).to receive(:new).and_return(fetcher)

    # Allow Redis for alert callbacks
    allow(Redis).to receive(:new).and_return(redis)
    allow(redis).to receive(:publish)
    allow(redis).to receive(:close)
    allow(redis).to receive(:get)
    allow(redis).to receive(:setex)
    allow(redis).to receive(:del)
  end

  describe 'GET /api/prices' do
    let!(:alert) { create(:alert, symbol: 'BTCUSDT') }

    context 'with available prices' do
      it 'returns prices from PriceFetcher' do
        price_data = {
          symbol: 'BTCUSDT',
          price: 45000.0,
          timestamp: Time.now.to_i,
          cached: true,
          stale: false
        }

        allow(fetcher).to receive(:fetch_many).with([ 'BTCUSDT' ]).and_return([ price_data ])

        get '/api/prices'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['prices']).to be_an(Array)
        expect(json['prices'].first['symbol']).to eq('BTCUSDT')
        expect(json['prices'].first['price']).to eq(45000.0)
      end
    end

    context 'with no available prices' do
      it 'returns empty array' do
        allow(fetcher).to receive(:fetch_many).with([ 'BTCUSDT' ]).and_return([])

        get '/api/prices'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['prices']).to eq([])
      end
    end

    context 'with multiple symbols' do
      it 'fetches all symbols' do
        create(:alert, symbol: 'ETHUSDT')

        allow(fetcher).to receive(:fetch_many).with([ 'BTCUSDT', 'ETHUSDT' ]).and_return([
          { symbol: 'BTCUSDT', price: 45000.0, timestamp: Time.now.to_i, cached: true, stale: false },
          { symbol: 'ETHUSDT', price: 3000.0, timestamp: Time.now.to_i, cached: true, stale: false }
        ])

        get '/api/prices'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['count']).to eq(2)
      end
    end
  end

  describe 'GET /api/prices/:id' do
    context 'with available price' do
      it 'returns the price' do
        price_data = {
          symbol: 'BTCUSDT',
          price: 45000.0,
          timestamp: Time.now.to_i,
          data: {},
          cached: true,
          stale: false
        }

        allow(fetcher).to receive(:fetch).with('BTCUSDT').and_return(price_data)

        get '/api/prices/BTCUSDT'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbol']).to eq('BTCUSDT')
        expect(json['price']).to eq(45000.0)
      end
    end

    context 'with stale cached price' do
      it 'returns the stale price' do
        price_data = {
          symbol: 'BTCUSDT',
          price: 45000.0,
          timestamp: Time.now.to_i - 3600,
          cached: true,
          stale: true
        }

        allow(fetcher).to receive(:fetch).with('BTCUSDT').and_return(price_data)

        get '/api/prices/BTCUSDT'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['stale']).to be true
      end
    end

    context 'with unavailable price' do
      it 'returns not found' do
        allow(fetcher).to receive(:fetch).with('ETHUSDT').and_return(nil)

        get '/api/prices/ETHUSDT'

        expect(response).to have_http_status(:not_found)
        json = JSON.parse(response.body)
        expect(json['error']).to eq('Price not found or unavailable')
      end
    end

    context 'when fetcher raises error' do
      it 'handles error gracefully' do
        allow(fetcher).to receive(:fetch).and_raise(StandardError, 'Redis error')

        get '/api/prices/BTCUSDT'

        expect(response).to have_http_status(:internal_server_error)
        json = JSON.parse(response.body)
        expect(json['error']).to eq('Failed to fetch price')
      end
    end
  end

  describe 'error handling in index' do
    it 'handles errors gracefully' do
      allow(Alert).to receive(:distinct).and_raise(StandardError, 'Database error')

      get '/api/prices'

      expect(response).to have_http_status(:internal_server_error)
      json = JSON.parse(response.body)
      expect(json['error']).to eq('Failed to fetch prices')
    end
  end
end
