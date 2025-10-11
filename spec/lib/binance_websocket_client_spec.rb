require 'rails_helper'
require_relative '../../lib/binance_websocket_client'

RSpec.describe BinanceWebSocketClient do
  let(:redis) { instance_double(Redis) }
  let(:logger) { instance_double(Logger, info: nil, warn: nil, error: nil, debug: nil, level: nil, 'level=': nil) }
  let(:ws) { instance_double(Faye::WebSocket::Client) }
  
  before do
    allow(Redis).to receive(:new).and_return(redis)
    allow(Logger).to receive(:new).and_return(logger)
    allow(redis).to receive(:publish)
    allow(redis).to receive(:set)
  end

  describe '#initialize' do
    it 'initializes with default values' do
      client = described_class.new

      expect(client.logger).to eq(logger)
      expect(client.redis).to eq(redis)
      expect(client.subscribed_symbols).to be_a(Set)
      expect(client.subscribed_symbols).to be_empty
      expect(client.last_prices).to eq({})
    end

    it 'creates Redis connection with correct URL' do
      ENV['REDIS_URL'] = 'redis://test.host:6379/1'
      
      expect(Redis).to receive(:new).with(url: 'redis://test.host:6379/1').and_return(redis)
      
      described_class.new
      
      ENV.delete('REDIS_URL')
    end

    it 'uses default Redis URL when ENV variable is not set' do
      ENV.delete('REDIS_URL')
      
      expect(Redis).to receive(:new).with(url: 'redis://localhost:6379/0').and_return(redis)
      
      described_class.new
    end

    it 'sets logger level to INFO' do
      expect(logger).to receive(:level=).with(Logger::INFO)
      
      described_class.new
    end
  end

  describe '#start' do
    let(:client) { described_class.new }

    before do
      allow(client).to receive(:load_symbols_from_alerts)
      allow(client).to receive(:connect_websocket)
      allow(client).to receive(:reload_symbols)
      allow(client).to receive(:send_ping)
      allow(client).to receive(:start_reload_listener)
      allow(EM).to receive(:run).and_yield
      allow(EM).to receive(:add_periodic_timer)
      allow(Signal).to receive(:trap)
    end

    it 'loads symbols from alerts' do
      expect(client).to receive(:load_symbols_from_alerts)
      
      client.start
    end

    it 'connects to websocket' do
      expect(client).to receive(:connect_websocket)
      
      client.start
    end

    it 'sets up periodic symbol reload timer' do
      expect(EM).to receive(:add_periodic_timer).with(10)
      
      client.start
    end

    it 'sets up periodic ping timer' do
      expect(EM).to receive(:add_periodic_timer).with(30)
      
      client.start
    end

    it 'starts reload listener' do
      expect(client).to receive(:start_reload_listener)
      
      client.start
    end

    it 'sets up signal handlers for graceful shutdown' do
      expect(Signal).to receive(:trap).with('INT')
      expect(Signal).to receive(:trap).with('TERM')
      
      client.start
    end

    it 'logs startup message' do
      expect(logger).to receive(:info).with('Starting Binance WebSocket Client')
      
      client.start
    end
  end

  describe '#stop' do
    let(:client) { described_class.new }

    before do
      allow(EM).to receive(:stop)
      allow(EM).to receive(:reactor_running?).and_return(true)
    end

    it 'logs shutdown message' do
      expect(logger).to receive(:info).with('Shutting down Binance WebSocket Client')
      
      client.stop
    end

    it 'closes websocket if connected' do
      client.instance_variable_set(:@ws, ws)
      allow(ws).to receive(:close)
      
      expect(ws).to receive(:close)
      
      client.stop
    end

    it 'stops EventMachine if running' do
      expect(EM).to receive(:reactor_running?).and_return(true)
      expect(EM).to receive(:stop)
      
      client.stop
    end

    it 'does not stop EventMachine if not running' do
      allow(EM).to receive(:reactor_running?).and_return(false)
      
      expect(EM).not_to receive(:stop)
      
      client.stop
    end
  end

  describe '#connect_websocket' do
    let(:client) { described_class.new }

    before do
      client.instance_variable_set(:@running, true)
      allow(Faye::WebSocket::Client).to receive(:new).and_return(ws)
      allow(ws).to receive(:on)
      allow(EM).to receive(:add_timer)
    end

    context 'when symbols are available' do
      before do
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT', 'ETHUSDT']))
      end

      it 'creates websocket connection with correct URL' do
        expected_url = "wss://stream.binance.com:9443/ws/btcusdt@ticker/ethusdt@ticker"
        
        expect(Faye::WebSocket::Client).to receive(:new).with(expected_url).and_return(ws)
        
        client.send(:connect_websocket)
      end

      it 'logs connection attempt' do
        expect(logger).to receive(:info).with(/Connecting to Binance WebSocket/)
        
        client.send(:connect_websocket)
      end

      it 'sets up websocket event handlers' do
        expect(ws).to receive(:on).with(:open)
        expect(ws).to receive(:on).with(:message)
        expect(ws).to receive(:on).with(:close)
        expect(ws).to receive(:on).with(:error)
        
        client.send(:connect_websocket)
      end
    end

    context 'when no symbols are available' do
      before do
        client.instance_variable_set(:@subscribed_symbols, Set.new)
      end

      it 'logs warning and schedules retry' do
        expect(logger).to receive(:warn).with(/No symbols to subscribe to/)
        expect(EM).to receive(:add_timer).with(5)
        
        client.send(:connect_websocket)
      end

      it 'does not create websocket connection' do
        expect(Faye::WebSocket::Client).not_to receive(:new)
        
        client.send(:connect_websocket)
      end
    end

    context 'when not running' do
      before do
        client.instance_variable_set(:@running, false)
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT']))
      end

      it 'does not connect' do
        expect(Faye::WebSocket::Client).not_to receive(:new)
        
        client.send(:connect_websocket)
      end
    end

    context 'websocket event handlers' do
      before do
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT']))
        @on_blocks = {}
        allow(ws).to receive(:on) do |event, &block|
          @on_blocks[event] = block
        end
        client.send(:connect_websocket)
      end

      describe 'on :open' do
        it 'logs connection success and publishes status' do
          expect(logger).to receive(:info).with('WebSocket connected to Binance')
          expect(redis).to receive(:publish).with('crypto_prices:status', anything)
          
          @on_blocks[:open].call(double('event'))
        end
      end

      describe 'on :message' do
        it 'handles incoming messages' do
          event = double('event', data: '{"e":"24hrTicker","s":"BTCUSDT","c":"50000"}')
          
          expect(client).to receive(:handle_message).with(event.data)
          
          @on_blocks[:message].call(event)
        end
      end

      describe 'on :close' do
        before do
          client.instance_variable_set(:@running, true)
          client.instance_variable_set(:@ws, ws)
        end

        it 'logs disconnection and publishes status' do
          event = double('event', code: 1000, reason: 'Normal closure')
          
          expect(logger).to receive(:warn).with(/WebSocket closed: 1000 - Normal closure/)
          expect(redis).to receive(:publish).with('crypto_prices:status', anything)
          
          @on_blocks[:close].call(event)
        end

        it 'schedules reconnection if still running' do
          event = double('event', code: 1000, reason: 'Normal closure')
          
          expect(EM).to receive(:add_timer).with(5)
          expect(logger).to receive(:info).with(/Reconnecting in 5s/)
          
          @on_blocks[:close].call(event)
        end

        it 'clears websocket reference' do
          event = double('event', code: 1000, reason: 'Normal closure')
          allow(EM).to receive(:add_timer)
          
          @on_blocks[:close].call(event)
          
          expect(client.ws).to be_nil
        end
      end

      describe 'on :error' do
        it 'logs the error' do
          event = double('event', message: 'Connection failed')
          
          expect(logger).to receive(:error).with('WebSocket error: Connection failed')
          
          @on_blocks[:error].call(event)
        end
      end
    end
  end

  describe '#handle_message' do
    let(:client) { described_class.new }

    context 'with valid ticker message' do
      let(:message_data) do
        {
          'e' => '24hrTicker',
          's' => 'BTCUSDT',
          'c' => '50000.50',
          'h' => '51000.00',
          'l' => '49000.00',
          'v' => '1234567.89',
          'P' => '2.5'
        }.to_json
      end

      it 'updates last prices' do
        client.send(:handle_message, message_data)
        
        expect(client.last_prices['BTCUSDT']).to eq(50000.50)
      end

      it 'publishes price update' do
        expect(client).to receive(:publish_price_update).with(
          'BTCUSDT',
          50000.50,
          hash_including('s' => 'BTCUSDT', 'c' => '50000.50')
        )
        
        client.send(:handle_message, message_data)
      end

      it 'logs debug message' do
        expect(logger).to receive(:debug).with(/BTCUSDT: \$50000\.5/)
        
        client.send(:handle_message, message_data)
      end
    end

    context 'with non-ticker message' do
      let(:message_data) do
        { 'e' => 'other_event' }.to_json
      end

      it 'does not update prices' do
        client.send(:handle_message, message_data)
        
        expect(client.last_prices).to be_empty
      end

      it 'does not publish price update' do
        expect(client).not_to receive(:publish_price_update)
        
        client.send(:handle_message, message_data)
      end
    end

    context 'with invalid JSON' do
      it 'logs error and continues' do
        expect(logger).to receive(:error).with(/Failed to parse message/)
        
        expect { client.send(:handle_message, 'invalid json') }.not_to raise_error
      end
    end

    context 'with unexpected error' do
      let(:message_data) { '{"e":"24hrTicker"}' }

      before do
        allow(client).to receive(:publish_price_update).and_raise(StandardError.new('Unexpected error'))
      end

      it 'logs error with backtrace' do
        expect(logger).to receive(:error).with(/Error handling message/)
        expect(logger).to receive(:error).with(anything) # backtrace
        
        client.send(:handle_message, message_data)
      end
    end
  end

  describe '#publish_price_update' do
    let(:client) { described_class.new }
    let(:full_data) do
      {
        's' => 'BTCUSDT',
        'c' => '50000.50',
        'h' => '51000.00',
        'l' => '49000.00',
        'v' => '1234567.89',
        'P' => '2.5'
      }
    end

    it 'publishes formatted price data to Redis' do
      allow(Time).to receive(:now).and_return(Time.at(1234567890))
      
      expected_payload = {
        symbol: 'BTCUSDT',
        price: 50000.50,
        timestamp: 1234567890,
        data: {
          high: 51000.0,
          low: 49000.0,
          volume: 1234567.89,
          price_change_percent: 2.5
        }
      }.to_json

      expect(redis).to receive(:publish).with('crypto_prices', expected_payload)
      
      client.send(:publish_price_update, 'BTCUSDT', 50000.50, full_data)
    end

    it 'handles nil values in additional data' do
      minimal_data = { 's' => 'BTCUSDT', 'c' => '50000' }
      
      expect(redis).to receive(:publish) do |channel, payload|
        data = JSON.parse(payload)
        expect(data['data']['high']).to be_nil
        expect(data['data']['low']).to be_nil
        expect(data['data']['volume']).to be_nil
        expect(data['data']['price_change_percent']).to be_nil
      end
      
      client.send(:publish_price_update, 'BTCUSDT', 50000, minimal_data)
    end

    it 'handles Redis errors gracefully' do
      allow(redis).to receive(:publish).and_raise(Redis::BaseError.new('Connection error'))
      
      expect(logger).to receive(:error).with(/Failed to publish price update/)
      expect { client.send(:publish_price_update, 'BTCUSDT', 50000, full_data) }.not_to raise_error
    end
  end

  describe '#publish_status' do
    let(:client) { described_class.new }

    before do
      client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT', 'ETHUSDT']))
    end

    it 'publishes status to Redis status channel' do
      allow(Time).to receive(:now).and_return(Time.at(1234567890))
      
      expected_payload = {
        type: 'status',
        status: 'connected',
        timestamp: 1234567890,
        subscribed_symbols: ['BTCUSDT', 'ETHUSDT']
      }.to_json

      expect(redis).to receive(:publish).with('crypto_prices:status', expected_payload)
      
      client.send(:publish_status, 'connected')
    end

    it 'handles Redis errors gracefully' do
      allow(redis).to receive(:publish).and_raise(Redis::BaseError.new('Connection error'))
      
      expect(logger).to receive(:error).with(/Failed to publish status/)
      expect { client.send(:publish_status, 'connected') }.not_to raise_error
    end
  end

  describe '#send_ping' do
    let(:client) { described_class.new }

    context 'when websocket is connected' do
      before do
        client.instance_variable_set(:@ws, ws)
        allow(ws).to receive(:ready_state).and_return(Faye::WebSocket::API::OPEN)
      end

      it 'logs debug message' do
        expect(logger).to receive(:debug).with('Sending ping')
        
        client.send(:send_ping)
      end

      it 'updates last ping timestamp' do
        test_time = Time.at(1234567890)
        allow(Time).to receive(:now).and_return(test_time)
        
        client.send(:send_ping)
        
        expect(client.instance_variable_get(:@last_ping)).to eq(test_time)
      end
    end

    context 'when websocket is not connected' do
      before do
        client.instance_variable_set(:@ws, nil)
      end

      it 'does not log ping message' do
        expect(logger).not_to receive(:debug).with('Sending ping')
        
        client.send(:send_ping)
      end
    end

    it 'always publishes heartbeat' do
      expect(client).to receive(:publish_heartbeat)
      
      client.send(:send_ping)
    end
  end

  describe '#publish_heartbeat' do
    let(:client) { described_class.new }

    it 'sets heartbeat timestamp in Redis with expiration' do
      allow(Time).to receive(:now).and_return(Time.at(1234567890))
      
      expect(redis).to receive(:set).with('websocket:heartbeat', 1234567890, ex: 120)
      
      client.send(:publish_heartbeat)
    end

    it 'sets process PID in Redis with expiration' do
      expect(redis).to receive(:set).with('websocket:pid', Process.pid, ex: 120)
      
      client.send(:publish_heartbeat)
    end

    it 'handles Redis errors gracefully' do
      allow(redis).to receive(:set).and_raise(Redis::BaseError.new('Connection error'))
      
      expect(logger).to receive(:error).with(/Failed to publish heartbeat/)
      expect { client.send(:publish_heartbeat) }.not_to raise_error
    end
  end

  describe '#load_symbols_from_alerts' do
    let(:client) { described_class.new }

    context 'when database is available' do
      before do
        allow(Alert).to receive(:distinct).and_return(Alert)
        allow(Alert).to receive(:pluck).with(:symbol).and_return(['BTCUSDT', 'ETHUSDT', 'ADAUSDT'])
      end

      it 'loads symbols from database' do
        client.send(:load_symbols_from_alerts)
        
        expect(client.subscribed_symbols).to eq(Set.new(['BTCUSDT', 'ETHUSDT', 'ADAUSDT']))
      end

      it 'logs loaded symbols when count changes' do
        expect(logger).to receive(:info).with(/Loaded 3 symbols from database/)
        
        client.send(:load_symbols_from_alerts)
      end

      it 'does not log when count is unchanged' do
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT', 'ETHUSDT', 'ADAUSDT']))
        
        expect(logger).not_to receive(:info).with(/Loaded/)
        
        client.send(:load_symbols_from_alerts)
      end
    end

    context 'when database is unavailable' do
      before do
        allow(Alert).to receive(:distinct).and_raise(StandardError.new('Database connection failed'))
      end

      it 'uses default symbols' do
        expect(logger).to receive(:error).with(/Failed to load symbols from database/)
        
        client.send(:load_symbols_from_alerts)
        
        expect(client.subscribed_symbols).to eq(Set.new(['BTCUSDT', 'ETHUSDT', 'ADAUSDT']))
      end

      it 'logs the error' do
        expect(logger).to receive(:error).with(/Failed to load symbols from database/)
        
        client.send(:load_symbols_from_alerts)
      end
    end
  end

  describe '#reload_symbols' do
    let(:client) { described_class.new }

    before do
      allow(client).to receive(:load_symbols_from_alerts)
      allow(client).to receive(:connect_websocket)
    end

    context 'when symbols changed' do
      before do
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT']))
        
        # Simulate load_symbols_from_alerts changing the symbols
        allow(client).to receive(:load_symbols_from_alerts) do
          client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT', 'ETHUSDT']))
        end
      end

      it 'logs the change' do
        expect(logger).to receive(:info).with(/Symbols changed.*reconnecting WebSocket/)
        
        client.send(:reload_symbols)
      end

      context 'when websocket is connected' do
        before do
          client.instance_variable_set(:@ws, ws)
          allow(ws).to receive(:close)
        end

        it 'closes existing websocket' do
          expect(ws).to receive(:close)
          
          client.send(:reload_symbols)
        end
      end

      context 'when websocket is not connected' do
        before do
          client.instance_variable_set(:@ws, nil)
        end

        it 'connects websocket' do
          expect(client).to receive(:connect_websocket)
          
          client.send(:reload_symbols)
        end
      end
    end

    context 'when symbols unchanged' do
      before do
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT']))
        
        allow(client).to receive(:load_symbols_from_alerts) do
          client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT']))
        end
      end

      it 'does not reconnect' do
        expect(logger).not_to receive(:info).with(/reconnecting/)
        expect(client).not_to receive(:connect_websocket)
        
        client.send(:reload_symbols)
      end
    end
  end

  describe '#start_reload_listener' do
    let(:client) { described_class.new }
    let(:reload_redis) { instance_double(Redis) }
    let(:thread) { double('Thread') }

    before do
      allow(Redis).to receive(:new).and_return(redis, reload_redis)
      allow(Thread).to receive(:new).and_return(thread)
      allow(reload_redis).to receive(:subscribe)
      allow(EM).to receive(:next_tick)
    end

    it 'creates a new thread for reload listener' do
      expect(Thread).to receive(:new).and_return(thread)
      
      client.send(:start_reload_listener)
    end

    it 'creates a new Redis connection in the thread' do
      thread_block = nil
      allow(Thread).to receive(:new) do |&block|
        thread_block = block
        thread
      end
      
      client.send(:start_reload_listener)
      
      expect(Redis).to receive(:new).with(url: ENV.fetch('REDIS_URL', 'redis://localhost:6379/0'))
      
      thread_block.call if thread_block
    end

    it 'subscribes to websocket:reload channel' do
      thread_block = nil
      allow(Thread).to receive(:new) do |&block|
        thread_block = block
        thread
      end
      
      client.send(:start_reload_listener)
      
      expect(reload_redis).to receive(:subscribe).with('websocket:reload')
      
      thread_block.call if thread_block
    end

    it 'handles errors gracefully' do
      allow(Thread).to receive(:new) do |&block|
        block.call
        thread
      end
      allow(reload_redis).to receive(:subscribe).and_raise(StandardError.new('Subscription error'))
      
      expect(logger).to receive(:error).with(/Error in reload listener/)
      
      client.send(:start_reload_listener)
    end
  end

  describe 'constants' do
    it 'defines correct Binance WebSocket URL' do
      expect(BinanceWebSocketClient::BINANCE_WS_URL).to eq('wss://stream.binance.com:9443/ws')
    end

    it 'defines reasonable reconnect delay' do
      expect(BinanceWebSocketClient::RECONNECT_DELAY).to eq(5)
    end

    it 'defines reasonable ping interval' do
      expect(BinanceWebSocketClient::PING_INTERVAL).to eq(30)
    end

    it 'defines correct Redis channel' do
      expect(BinanceWebSocketClient::REDIS_CHANNEL).to eq('crypto_prices')
    end
  end

  describe 'integration scenarios' do
    let(:client) { described_class.new }

    context 'full message processing flow' do
      let(:ticker_message) do
        {
          'e' => '24hrTicker',
          's' => 'BTCUSDT',
          'c' => '50000.50',
          'h' => '51000.00',
          'l' => '49000.00',
          'v' => '1234567.89',
          'P' => '2.5'
        }.to_json
      end

      it 'processes ticker message from reception to Redis publish' do
        allow(Time).to receive(:now).and_return(Time.at(1234567890))
        
        expect(redis).to receive(:publish).with('crypto_prices', anything)
        expect(logger).to receive(:debug).with(/BTCUSDT: \$50000\.5/)
        
        client.send(:handle_message, ticker_message)
        
        expect(client.last_prices['BTCUSDT']).to eq(50000.50)
      end
    end

    context 'symbol change triggering reconnection' do
      before do
        client.instance_variable_set(:@subscribed_symbols, Set.new(['BTCUSDT']))
        client.instance_variable_set(:@ws, ws)
        
        allow(Alert).to receive(:distinct).and_return(Alert)
        allow(Alert).to receive(:pluck).with(:symbol).and_return(['BTCUSDT', 'ETHUSDT'])
        allow(ws).to receive(:close)
      end

      it 'detects symbol changes and triggers reconnection' do
        expect(logger).to receive(:info).with(/Loaded 2 symbols/)
        expect(logger).to receive(:info).with(/Symbols changed.*reconnecting/)
        expect(ws).to receive(:close)
        
        client.send(:reload_symbols)
        
        expect(client.subscribed_symbols).to include('BTCUSDT', 'ETHUSDT')
      end
    end
  end
end

