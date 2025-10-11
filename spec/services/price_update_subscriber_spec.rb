require 'rails_helper'

RSpec.describe PriceUpdateSubscriber do
  let(:redis_subscriber) { instance_double(Redis) }
  let(:redis_writer) { instance_double(Redis) }
  let(:shutdown_redis) { instance_double(Redis) }

  before do
    allow(Redis).to receive(:new).and_return(redis_subscriber, redis_writer, shutdown_redis)
    allow(redis_subscriber).to receive(:close)
    allow(redis_writer).to receive(:close)
    allow(shutdown_redis).to receive(:close)
    allow(shutdown_redis).to receive(:publish)
  end

  describe '#initialize' do
    it 'creates two Redis connections' do
      expect(Redis).to receive(:new).with(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0")).twice.and_return(redis_subscriber, redis_writer)

      described_class.new

      expect(redis_subscriber).not_to have_received(:close)
      expect(redis_writer).not_to have_received(:close)
    end
  end

  describe '#start' do
    let(:subscriber) { described_class.new }

    before do
      allow(redis_subscriber).to receive(:subscribe)
      allow(redis_subscriber).to receive(:unsubscribe)
    end

    it 'starts the subscriber thread' do
      subscriber.start
      expect(subscriber.instance_variable_get(:@running)).to be true
      expect(subscriber.instance_variable_get(:@thread)).to be_a(Thread)
      expect(subscriber.instance_variable_get(:@thread).name).to eq('price-subscriber')

      # Clean up
      subscriber.stop
    end

    it 'does not start multiple times' do
      subscriber.start
      thread1 = subscriber.instance_variable_get(:@thread)

      subscriber.start
      thread2 = subscriber.instance_variable_get(:@thread)

      expect(thread1).to eq(thread2)

      # Clean up
      subscriber.stop
    end
  end

  describe '#stop' do
    let(:subscriber) { described_class.new }

    before do
      allow(redis_subscriber).to receive(:subscribe)
      allow(redis_subscriber).to receive(:unsubscribe)
    end

    it 'stops the subscriber gracefully' do
      subscriber.start
      expect(subscriber.instance_variable_get(:@running)).to be true

      subscriber.stop

      expect(subscriber.instance_variable_get(:@running)).to be false
      expect(shutdown_redis).to have_received(:publish)
      expect(shutdown_redis).to have_received(:close)
    end

    it 'does nothing if not running' do
      expect { subscriber.stop }.not_to raise_error
    end
  end

  describe '#handle_price_update' do
    let(:subscriber) { described_class.new }
    let(:message) do
      {
        symbol: 'BTCUSDT',
        price: 50000.0,
        timestamp: Time.current.to_i,
        data: { high: 51000, low: 49000 }
      }.to_json
    end

    before do
      allow(ActionCable.server).to receive(:broadcast)
      allow(AlertChecker).to receive(:check)
      allow(redis_writer).to receive(:setex)
    end

    it 'caches the price in Redis using writer connection' do
      subscriber.send(:handle_price_update, message)

      expect(redis_writer).to have_received(:setex).with('price:BTCUSDT', 60, anything)
      expect(redis_writer).to have_received(:setex).with('stale_price:BTCUSDT', 3600, anything)
    end

    it 'broadcasts to Action Cable' do
      subscriber.send(:handle_price_update, message)

      expect(ActionCable.server).to have_received(:broadcast).with(
        "prices",
        hash_including(
          symbol: 'BTCUSDT',
          price: 50000.0
        )
      )
    end

    it 'triggers alert checker' do
      subscriber.send(:handle_price_update, message)

      expect(AlertChecker).to have_received(:check).with('BTCUSDT', 50000.0)
    end

    it 'ignores shutdown messages' do
      shutdown_message = { type: 'shutdown' }.to_json

      subscriber.send(:handle_price_update, shutdown_message)

      expect(redis_writer).not_to have_received(:setex)
      expect(ActionCable.server).not_to have_received(:broadcast)
      expect(AlertChecker).not_to have_received(:check)
    end

    it 'handles invalid JSON gracefully' do
      expect(Rails.logger).to receive(:error).with(/Failed to parse price update/)

      subscriber.send(:handle_price_update, 'invalid json')
    end

    it 'ignores messages without symbol or price' do
      incomplete_message = { symbol: 'BTCUSDT' }.to_json

      subscriber.send(:handle_price_update, incomplete_message)

      expect(redis_writer).not_to have_received(:setex)
      expect(ActionCable.server).not_to have_received(:broadcast)
      expect(AlertChecker).not_to have_received(:check)
    end

    it 'continues processing even if caching fails' do
      allow(redis_writer).to receive(:setex).and_raise(Redis::BaseError, 'Connection error')

      expect { subscriber.send(:handle_price_update, message) }.not_to raise_error

      # Should still broadcast and check alerts
      expect(ActionCable.server).to have_received(:broadcast)
      expect(AlertChecker).to have_received(:check)
    end
  end

  describe '#cache_price' do
    let(:subscriber) { described_class.new }

    it 'caches price data in correct format using writer connection' do
      expect(redis_writer).to receive(:setex).with('price:BTCUSDT', 60, /"price":50000/)
      expect(redis_writer).to receive(:setex).with('stale_price:BTCUSDT', 3600, /"price":50000/)

      subscriber.send(:cache_price, 'BTCUSDT', 50000, Time.current.to_i, { high: 51000 })
    end

    it 'handles Redis errors gracefully' do
      allow(redis_writer).to receive(:setex).and_raise(Redis::BaseError)

      expect { 
        subscriber.send(:cache_price, 'BTCUSDT', 50000, Time.current.to_i, {})
      }.not_to raise_error
    end
  end

  describe 'error resilience' do
    let(:subscriber) { described_class.new }

    before do
      allow(redis_subscriber).to receive(:subscribe)
      allow(redis_subscriber).to receive(:unsubscribe)
    end

    it 'handles Redis connection errors with retry' do
      attempts = 0
      allow(redis_subscriber).to receive(:subscribe) do
        attempts += 1
        if attempts == 1
          raise Redis::BaseConnectionError.new('Connection lost')
        else
          # Second attempt succeeds (after retry)
          nil
        end
      end

      expect(Rails.logger).to receive(:error).with(/Redis connection error/)
      
      # Start in background to avoid blocking test
      subscriber.start
      
      # Give it time to process
      sleep 0.1
      
      subscriber.stop
    end

    it 'logs errors and backtrace on unexpected errors' do
      allow(redis_subscriber).to receive(:subscribe).and_raise(StandardError.new('Unexpected'))
      
      expect(Rails.logger).to receive(:error).with(/Price subscriber error/)
      expect(Rails.logger).to receive(:error).with(anything) # backtrace
      
      subscriber.start
      sleep 0.1
      subscriber.stop
    end

    it 'handles ensure block execution' do
      allow(redis_subscriber).to receive(:subscribe).and_raise(StandardError.new('Error'))
      allow(Rails.logger).to receive(:info)
      
      subscriber.start
      sleep 0.1
      
      expect { subscriber.stop }.not_to raise_error
      sleep 0.2
    end

    it 'handles errors during unsubscribe gracefully' do
      subscriber.start
      
      allow(redis_subscriber).to receive(:unsubscribe).and_raise(Redis::BaseError.new('Unsubscribe failed'))
      
      expect(Rails.logger).to receive(:error).with(/Error during unsubscribe/)
      expect { subscriber.stop }.not_to raise_error
    end

    it 'waits for thread to finish with timeout' do
      subscriber.start
      thread = subscriber.instance_variable_get(:@thread)
      
      expect(thread).to receive(:join).with(5)
      
      subscriber.stop
    end

    it 'handles error in price update with backtrace' do
      allow(ActionCable.server).to receive(:broadcast).and_raise(StandardError.new('Broadcast failed'))
      allow(redis_writer).to receive(:setex)
      
      message = {
        symbol: 'BTCUSDT',
        price: 50000,
        timestamp: Time.current.to_i,
        data: {}
      }.to_json
      
      expect(Rails.logger).to receive(:error).with(/Error handling price update/)
      expect(Rails.logger).to receive(:error).with(anything) # backtrace
      
      subscriber.send(:handle_price_update, message)
    end
  end

  describe '.start class method' do
    it 'creates instance and starts it' do
      instance = instance_double(described_class)
      allow(described_class).to receive(:new).and_return(instance)
      expect(instance).to receive(:start)
      
      described_class.start
    end
  end
end
