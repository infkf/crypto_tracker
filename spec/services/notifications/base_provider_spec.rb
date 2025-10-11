require 'rails_helper'

RSpec.describe Notifications::BaseProvider do
  let(:channel) { create(:notification_channel, channel_type: 'browser', enabled: true) }
  let(:alert) { create(:alert, symbol: 'BTCUSDT', direction: 'up', threshold_price: 45000) }
  let(:trigger) { create(:alert_trigger, alert: alert, price: 45100, triggered_at: Time.current) }

  # Create a concrete subclass for testing
  let(:concrete_provider) do
    Class.new(described_class) do
      def send_notification(alert, trigger)
        "Sent notification"
      end
    end
  end

  let(:provider) { concrete_provider.new(channel) }

  describe '#initialize' do
    it 'sets the channel' do
      expect(provider.channel).to eq(channel)
    end
  end

  describe '#send_notification' do
    it 'raises NotImplementedError in base class' do
      base_provider = described_class.new(channel)
      
      expect {
        base_provider.send_notification(alert, trigger)
      }.to raise_error(NotImplementedError, /must implement #send_notification/)
    end

    it 'can be implemented by subclass' do
      expect(provider.send_notification(alert, trigger)).to eq("Sent notification")
    end
  end

  describe '#available?' do
    context 'when channel is enabled' do
      it 'returns true' do
        expect(provider.available?).to be true
      end
    end

    context 'when channel is disabled' do
      before do
        channel.update(enabled: false)
      end

      it 'returns false' do
        expect(provider.available?).to be false
      end
    end
  end

  describe '#format_message' do
    context 'with up direction' do
      it 'formats message with up emoji' do
        message = provider.send(:format_message, alert, trigger)

        expect(message[:title]).to eq('📈 Crypto Alert: BTCUSDT')
        expect(message[:message]).to include('crossed UP through $45000')
        expect(message[:message]).to include('Current price: $45100.0')
        expect(message[:alert_id]).to eq(alert.id)
        expect(message[:symbol]).to eq('BTCUSDT')
        expect(message[:direction]).to eq('up')
        expect(message[:threshold]).to eq(45000.0)
        expect(message[:current_price]).to eq(45100.0)
        expect(message[:triggered_at]).to be_present
      end
    end

    context 'with down direction' do
      let(:alert) { create(:alert, symbol: 'ETHUSDT', direction: 'down', threshold_price: 3000) }
      let(:trigger) { create(:alert_trigger, alert: alert, price: 2950) }

      it 'formats message with down emoji' do
        message = provider.send(:format_message, alert, trigger)

        expect(message[:title]).to eq('📉 Crypto Alert: ETHUSDT')
        expect(message[:message]).to include('crossed DOWN through $3000')
        expect(message[:message]).to include('Current price: $2950.0')
        expect(message[:direction]).to eq('down')
      end
    end
  end

  describe '#log_error' do
    it 'logs error message' do
      expect(Rails.logger).to receive(:error).with(/test error message/)

      provider.send(:log_error, 'test error message')
    end

    it 'logs error with exception' do
      error = StandardError.new('test exception')
      
      expect(Rails.logger).to receive(:error).with(/test error/)
      expect(Rails.logger).to receive(:error).with(/test exception/)

      provider.send(:log_error, 'test error', error)
    end
  end

  describe '#log_info' do
    it 'logs info message' do
      expect(Rails.logger).to receive(:info).with(/test info message/)

      provider.send(:log_info, 'test info message')
    end
  end
end

