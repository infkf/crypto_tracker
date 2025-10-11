require 'rails_helper'

RSpec.describe WebsocketHealthCheckJob, type: :job do
  let(:redis) { instance_double(Redis) }
  let(:job) { described_class.new }

  before do
    allow(Redis).to receive(:new).and_return(redis)
    allow(redis).to receive(:set) # Allow any set calls
    allow(WebsocketHealthCheckJob).to receive(:set).and_return(WebsocketHealthCheckJob)
    allow(WebsocketHealthCheckJob).to receive(:perform_later)
  end

  describe '#perform' do
    context 'when websocket is healthy' do
      it 'publishes healthy status' do
        allow(redis).to receive(:get).with('websocket:heartbeat').and_return(Time.now.to_i.to_s)
        allow(redis).to receive(:get).with('websocket:pid').and_return('12345')
        expect(redis).to receive(:publish).with('websocket:health', a_string_including('"status":"healthy"'))

        job.perform
      end
    end

    context 'when websocket is unhealthy' do
      before do
        allow(redis).to receive(:get).with('websocket:heartbeat').and_return((Time.now - 120).to_i.to_s)
        allow(redis).to receive(:get).with('websocket:pid').and_return('12345')
      end

      it 'publishes unhealthy status' do
        allow(job).to receive(:process_exists?).and_return(false)
        expect(redis).to receive(:publish).with('websocket:health', a_string_including('"status":"unhealthy"'))

        job.perform
      end

      it 'kills stale process if it exists' do
        allow(job).to receive(:process_exists?).with(12345).and_return(true)
        expect(job).to receive(:kill_process).with(12345)
        allow(redis).to receive(:publish)

        job.perform
      end
    end

    context 'when no heartbeat exists' do
      it 'publishes unhealthy status' do
        allow(redis).to receive(:get).with('websocket:heartbeat').and_return(nil)
        allow(redis).to receive(:get).with('websocket:pid').and_return(nil)
        expect(redis).to receive(:publish).with('websocket:health', a_string_including('"status":"unhealthy"'))

        job.perform
      end
    end
  end

  describe '#process_exists?' do
    it 'returns true if process exists' do
      allow(Process).to receive(:kill).with(0, 12345).and_return(1)
      expect(job.send(:process_exists?, 12345)).to be true
    end

    it 'returns false if process does not exist' do
      allow(Process).to receive(:kill).with(0, 12345).and_raise(Errno::ESRCH)
      expect(job.send(:process_exists?, 12345)).to be false
    end

    it 'returns true when process exists but no permission (EPERM)' do
      allow(Process).to receive(:kill).with(0, 12345).and_raise(Errno::EPERM)
      expect(job.send(:process_exists?, 12345)).to be true
    end
  end

  describe '#kill_process' do
    it 'sends TERM signal to process' do
      expect(Process).to receive(:kill).with('TERM', 12345)
      job.send(:kill_process, 12345)
    end

    it 'handles errors gracefully when killing process fails' do
      allow(Process).to receive(:kill).with('TERM', 12345).and_raise(StandardError.new('Permission denied'))
      expect { job.send(:kill_process, 12345) }.not_to raise_error
    end
  end

  describe 'error handling' do
    before do
      allow(redis).to receive(:get).and_raise(Redis::BaseError.new('Connection error'))
    end

    it 'handles Redis errors and schedules retry' do
      expect(WebsocketHealthCheckJob).to receive(:set).with(wait: 30.seconds).and_return(WebsocketHealthCheckJob)
      expect(WebsocketHealthCheckJob).to receive(:perform_later)

      expect { job.perform }.not_to raise_error
    end

    it 'logs the error when Redis fails' do
      expect(Rails.logger).to receive(:error).with(/WebSocket health check failed/)
      expect(Rails.logger).to receive(:error).with(anything) # backtrace

      job.perform
    end
  end

  describe 'scheduling' do
    before do
      allow(redis).to receive(:get).with('websocket:heartbeat').and_return(Time.now.to_i.to_s)
      allow(redis).to receive(:get).with('websocket:pid').and_return('12345')
      allow(redis).to receive(:publish)
    end

    it 'schedules next check after healthy status' do
      expect(WebsocketHealthCheckJob).to receive(:set).with(wait: 30.seconds).and_return(WebsocketHealthCheckJob)
      expect(WebsocketHealthCheckJob).to receive(:perform_later)

      job.perform
    end

    it 'updates last health check timestamp' do
      expect(redis).to receive(:set).with('websocket:last_health_check', kind_of(Integer))

      job.perform
    end
  end
end
