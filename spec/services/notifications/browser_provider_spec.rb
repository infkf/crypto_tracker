require 'rails_helper'

RSpec.describe Notifications::BrowserProvider do
  let(:channel) { create(:notification_channel, channel_type: 'browser') }
  let(:provider) { described_class.new(channel) }
  let(:alert) { create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up') }
  let(:trigger) { create(:alert_trigger, alert: alert, price: 45100) }

  describe '#send_notification' do
    it 'broadcasts via Action Cable' do
      expect(ActionCable.server).to receive(:broadcast).with(
        "notifications",
        hash_including(type: "alert")
      )

      result = provider.send_notification(alert, trigger)
      expect(result).to be true
    end

    it 'includes formatted message data' do
      expect(ActionCable.server).to receive(:broadcast).with(
        "notifications",
        hash_including(
          type: "alert",
          data: hash_including(
            symbol: 'BTCUSDT',
            current_price: 45100.0,
            threshold: 45000.0,
            direction: 'up'
          )
        )
      )

      provider.send_notification(alert, trigger)
    end

    context 'when channel is disabled' do
      before { channel.update(enabled: false) }

      it 'returns false' do
        result = provider.send_notification(alert, trigger)
        expect(result).to be false
      end

      it 'does not broadcast' do
        expect(ActionCable.server).not_to receive(:broadcast)
        provider.send_notification(alert, trigger)
      end
    end

    context 'when broadcast fails' do
      it 'handles error gracefully' do
        allow(ActionCable.server).to receive(:broadcast).and_raise(StandardError, 'Connection error')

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
