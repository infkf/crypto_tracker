require 'rails_helper'

RSpec.describe Notifications::LogProvider do
  let(:log_path) { Rails.root.join('tmp', 'test_alerts.log') }
  let(:channel) { create(:notification_channel, :log_channel, config: { 'log_path' => log_path.to_s }) }
  let(:provider) { described_class.new(channel) }
  let(:alert) { create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up') }
  let(:trigger) { create(:alert_trigger, alert: alert, price: 45100) }

  after do
    File.delete(log_path) if File.exist?(log_path)
  end

  describe '#send_notification' do
    it 'writes to log file' do
      result = provider.send_notification(alert, trigger)

      expect(result).to be true
      expect(File.exist?(log_path)).to be true
      log_contents = File.read(log_path)
      expect(log_contents).to include('BTCUSDT')
      expect(log_contents).to include('45100')
    end

    it 'includes full alert details' do
      provider.send_notification(alert, trigger)

      log_contents = File.read(log_path)
      expect(log_contents).to include('BTCUSDT')
      expect(log_contents).to include('45000')
      expect(log_contents).to include('45100')
      expect(log_contents).to match(/up|UP/)
    end

    it 'creates log directory if missing' do
      custom_path = Rails.root.join('tmp', 'nested', 'dir', 'alerts.log')
      custom_channel = create(:notification_channel, channel_type: 'log', 
                              config: { 'log_path' => custom_path.to_s })
      custom_provider = described_class.new(custom_channel)

      custom_provider.send_notification(alert, trigger)

      expect(File.exist?(custom_path)).to be true
      
      # Cleanup
      FileUtils.rm_rf(Rails.root.join('tmp', 'nested'))
    end

    context 'when channel is disabled' do
      before { channel.update(enabled: false) }

      it 'returns false' do
        result = provider.send_notification(alert, trigger)
        expect(result).to be false
      end

      it 'does not write to log' do
        provider.send_notification(alert, trigger)
        expect(File.exist?(log_path)).to be false
      end
    end

    context 'when file write fails' do
      it 'handles error gracefully' do
        allow(File).to receive(:open).and_raise(Errno::EACCES, 'Permission denied')

        result = provider.send_notification(alert, trigger)
        expect(result).to be false
      end
    end
  end

  describe '#available?' do
    it 'returns true when enabled' do
      expect(provider.available?).to be true
    end

    it 'returns false when disabled' do
      channel.update(enabled: false)
      expect(provider.available?).to be false
    end
  end
end
