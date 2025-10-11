require 'rails_helper'
require 'webmock/rspec'

RSpec.describe PriceFetcher do
  let(:redis) { instance_double(Redis) }
  let(:fetcher) { described_class.new }

  before do
    allow(Redis).to receive(:new).and_return(redis)
    allow(redis).to receive(:close)
  end

  describe '#fetch' do
    let(:symbol) { 'BTCUSDT' }

    context 'with cached price' do
      it 'returns cached price without hitting Binance API' do
        cached_data = {
          price: 45000.0,
          timestamp: Time.current.to_i,
          data: { symbol: 'BTCUSDT' }
        }.to_json

        allow(redis).to receive(:get).with('price:BTCUSDT').and_return(cached_data)

        result = fetcher.fetch(symbol)

        expect(result[:symbol]).to eq('BTCUSDT')
        expect(result[:price]).to eq(45000.0)
        expect(result[:cached]).to be true
        expect(result[:stale]).to be false
      end
    end

    context 'without cached price' do
      before do
        allow(redis).to receive(:get).with('price:BTCUSDT').and_return(nil)
        allow(redis).to receive(:setex)
      end

      it 'fetches from Binance API successfully' do
        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
          .to_return(
            status: 200,
            body: { symbol: 'BTCUSDT', price: '45000.50' }.to_json,
            headers: { 'Content-Type' => 'application/json' }
          )

        result = fetcher.fetch(symbol)

        expect(result[:symbol]).to eq('BTCUSDT')
        expect(result[:price]).to eq(45000.50)
        expect(result[:cached]).to be false
        expect(redis).to have_received(:setex).twice # fresh and stale cache
      end

      it 'handles timeout with stale cache fallback' do
        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
          .to_timeout

        stale_data = {
          price: 44000.0,
          timestamp: Time.current.to_i - 3600,
          data: {}
        }.to_json

        allow(redis).to receive(:get).with('price:BTCUSDT').and_return(nil)
        allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(stale_data)

        result = fetcher.fetch(symbol)

        expect(result[:symbol]).to eq('BTCUSDT')
        expect(result[:price]).to eq(44000.0)
        expect(result[:stale]).to be true
      end

      it 'handles rate limiting with stale cache fallback' do
        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
          .to_return(
            status: 429,
            body: { msg: 'Rate limit exceeded' }.to_json
          )

        stale_data = {
          price: 44000.0,
          timestamp: Time.current.to_i - 3600,
          data: {}
        }.to_json

        allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(stale_data)

        result = fetcher.fetch(symbol)

        expect(result).not_to be_nil
        expect(result[:stale]).to be true
      end

      it 'returns nil when no cache and Binance fails' do
        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
          .to_return(status: 500)

        allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(nil)

        result = fetcher.fetch(symbol)

        expect(result).to be_nil
      end

      it 'handles 400 errors gracefully' do
        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=INVALID")
          .to_return(
            status: 400,
            body: { code: -1121, msg: 'Invalid symbol' }.to_json
          )

        allow(redis).to receive(:get).and_return(nil)

        result = fetcher.fetch('INVALID')

        expect(result).to be_nil
      end

      it 'times out after REQUEST_TIMEOUT seconds' do
        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
          .to_timeout

        allow(redis).to receive(:get).and_return(nil)

        expect {
          Timeout.timeout(PriceFetcher::REQUEST_TIMEOUT + 1) do
            fetcher.fetch(symbol)
          end
        }.not_to raise_error
      end
    end

    context 'with invalid cached data' do
      it 'handles JSON parse error and fetches from Binance' do
        allow(redis).to receive(:get).with('price:BTCUSDT').and_return('invalid json')

        stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
          .to_return(
            status: 200,
            body: { symbol: 'BTCUSDT', price: '45000.0' }.to_json
          )

        allow(redis).to receive(:setex)

        result = fetcher.fetch(symbol)

        expect(result[:price]).to eq(45000.0)
      end
    end
  end

  describe '#fetch_many' do
    it 'fetches multiple symbols' do
      symbols = [ 'BTCUSDT', 'ETHUSDT' ]

      btc_data = { price: 45000.0, timestamp: Time.current.to_i, data: {} }.to_json
      eth_data = { price: 3000.0, timestamp: Time.current.to_i, data: {} }.to_json

      allow(redis).to receive(:get).with('price:BTCUSDT').and_return(btc_data)
      allow(redis).to receive(:get).with('price:ETHUSDT').and_return(eth_data)

      results = fetcher.fetch_many(symbols)

      expect(results.size).to eq(2)
      expect(results[0][:symbol]).to eq('BTCUSDT')
      expect(results[1][:symbol]).to eq('ETHUSDT')
    end

    it 'filters out failed fetches' do
      symbols = [ 'BTCUSDT', 'INVALID' ]

      btc_data = { price: 45000.0, timestamp: Time.current.to_i, data: {} }.to_json

      allow(redis).to receive(:get).with('price:BTCUSDT').and_return(btc_data)
      allow(redis).to receive(:get).with('price:INVALID').and_return(nil)
      allow(redis).to receive(:get).with('stale_price:INVALID').and_return(nil)

      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=INVALID")
        .to_return(status: 400)

      results = fetcher.fetch_many(symbols)

      expect(results.size).to eq(1)
      expect(results[0][:symbol]).to eq('BTCUSDT')
    end

    it 'handles empty symbol list' do
      results = fetcher.fetch_many([])
      expect(results).to eq([])
    end
  end

  describe 'error handling' do
    before do
      allow(redis).to receive(:get).and_return(nil)
      allow(redis).to receive(:setex)
    end

    it 'handles network errors' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_raise(SocketError.new('Connection refused'))

      allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(nil)

      result = fetcher.fetch('BTCUSDT')
      expect(result).to be_nil
    end

    it 'handles connection refused' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_raise(Errno::ECONNREFUSED)

      allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(nil)

      result = fetcher.fetch('BTCUSDT')
      expect(result).to be_nil
    end

    it 'handles invalid JSON response' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_return(status: 200, body: 'not json')

      allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(nil)

      result = fetcher.fetch('BTCUSDT')
      expect(result).to be_nil
    end

    it 'handles server errors (500)' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_return(status: 500, body: 'Internal Server Error')

      allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(nil)

      result = fetcher.fetch('BTCUSDT')
      expect(result).to be_nil
    end

    it 'handles unexpected response codes' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_return(status: 301, body: 'Moved Permanently')

      allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return(nil)

      result = fetcher.fetch('BTCUSDT')
      expect(result).to be_nil
    end

    it 'handles invalid JSON in stale cache' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_return(status: 500)

      allow(redis).to receive(:get).with('price:BTCUSDT').and_return(nil)
      allow(redis).to receive(:get).with('stale_price:BTCUSDT').and_return('invalid json')

      result = fetcher.fetch('BTCUSDT')
      expect(result).to be_nil
    end

    it 'handles Redis cache errors gracefully' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_return(
          status: 200,
          body: { symbol: 'BTCUSDT', price: '45000.0' }.to_json
        )

      allow(redis).to receive(:get).and_return(nil)
      allow(redis).to receive(:setex).and_raise(Redis::BaseError.new('Cache write failed'))

      # Should still return the result even if caching fails
      result = fetcher.fetch('BTCUSDT')
      expect(result[:price]).to eq(45000.0)
    end

    it 'normalizes symbol to uppercase' do
      stub_request(:get, "https://api.binance.com/api/v3/ticker/price?symbol=BTCUSDT")
        .to_return(
          status: 200,
          body: { symbol: 'BTCUSDT', price: '45000.0' }.to_json
        )

      allow(redis).to receive(:get).and_return(nil)
      allow(redis).to receive(:setex)

      result = fetcher.fetch('btcusdt')
      expect(result[:symbol]).to eq('BTCUSDT')
    end
  end
end
