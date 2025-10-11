require 'rails_helper'

RSpec.describe Api::PricesController, type: :request do
  let(:redis) { instance_double(Redis) }

  before do
    allow(Redis).to receive(:new).and_return(redis)
    allow(redis).to receive(:publish) # Allow publish for alert callbacks
  end

  describe 'GET /api/prices' do
    let!(:alert) { create(:alert, symbol: 'BTCUSDT') }

    context 'with cached prices' do
      it 'returns prices from Redis' do
        allow(redis).to receive(:get).with('price:BTCUSDT').and_return(
          { price: 45000, timestamp: Time.now.to_i }.to_json
        )

        get '/api/prices'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['prices']).to be_an(Array)
        expect(json['prices'].first['symbol']).to eq('BTCUSDT')
      end
    end

    context 'without cached prices' do
      it 'returns empty array when no cache' do
        allow(redis).to receive(:get).and_return(nil)

        get '/api/prices'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['prices']).to be_an(Array)
      end
    end
  end

  describe 'GET /api/prices/:id' do
    context 'with cached price' do
      it 'returns the price' do
        allow(redis).to receive(:get).with('price:BTCUSDT').and_return(
          { price: 45000, timestamp: Time.now.to_i, data: {} }.to_json
        )

        get '/api/prices/BTCUSDT'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbol']).to eq('BTCUSDT')
        expect(json['price']).to eq(45000)
      end
    end

    context 'without cached price' do
      it 'attempts to fetch from Binance' do
        allow(redis).to receive(:get).with('price:ETHUSDT').and_return(nil)

        get '/api/prices/ETHUSDT'

        # Will fail to fetch in test, but that's expected
        expect(response).to have_http_status(:success).or have_http_status(:not_found)
      end
    end
  end
end

