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

    context 'when channel is disabled' do
      before { channel.update(enabled: false) }

      it 'returns false' do
        result = provider.send_notification(alert, trigger)
        expect(result).to be false
      end
    end
  end
end

