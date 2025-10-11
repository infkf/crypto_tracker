require 'rails_helper'

RSpec.describe NotificationDispatcher do
  let(:alert) { create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up') }
  let(:trigger) { create(:alert_trigger, alert: alert, price: 45100) }
  let(:dispatcher) { described_class.new }

  describe '#dispatch' do
    context 'with enabled channels' do
      let!(:browser_channel) { create(:notification_channel, channel_type: 'browser', enabled: true) }
      let!(:log_channel) { create(:notification_channel, :log_channel, enabled: true) }

      it 'sends to all enabled channels' do
        expect_any_instance_of(Notifications::BrowserProvider).to receive(:send_notification).and_return(true)
        expect_any_instance_of(Notifications::LogProvider).to receive(:send_notification).and_return(true)

        dispatcher.dispatch(alert, trigger)

        expect(trigger.reload.notification_status).to eq('sent')
      end

      it 'marks as sent if at least one succeeds' do
        allow_any_instance_of(Notifications::BrowserProvider).to receive(:send_notification).and_return(true)
        allow_any_instance_of(Notifications::LogProvider).to receive(:send_notification).and_return(false)

        dispatcher.dispatch(alert, trigger)

        expect(trigger.reload.notification_status).to eq('sent')
      end
    end

    context 'with no enabled channels' do
      it 'marks trigger as failed' do
        dispatcher.dispatch(alert, trigger)

        expect(trigger.reload.notification_status).to eq('failed')
      end
    end

    context 'when all notifications fail' do
      let!(:channel) { create(:notification_channel, enabled: true) }

      it 'marks trigger as failed' do
        allow_any_instance_of(Notifications::BrowserProvider).to receive(:send_notification).and_return(false)

        dispatcher.dispatch(alert, trigger)

        expect(trigger.reload.notification_status).to eq('failed')
      end
    end

    context 'when provider raises an error' do
      let!(:channel) { create(:notification_channel, enabled: true) }

      it 'handles the error and marks as failed' do
        allow_any_instance_of(Notifications::BrowserProvider).to receive(:send_notification)
          .and_raise(StandardError, 'Network error')

        expect { dispatcher.dispatch(alert, trigger) }.not_to raise_error

        expect(trigger.reload.notification_status).to eq('failed')
      end

      it 'continues to other providers after error' do
        browser_channel = create(:notification_channel, channel_type: 'browser', enabled: true)
        log_channel = create(:notification_channel, :log_channel, enabled: true)

        allow_any_instance_of(Notifications::BrowserProvider).to receive(:send_notification)
          .and_raise(StandardError, 'Error')
        allow_any_instance_of(Notifications::LogProvider).to receive(:send_notification).and_return(true)

        dispatcher.dispatch(alert, trigger)

        # Should still succeed if one provider works
        expect(trigger.reload.notification_status).to eq('sent')
      end
    end

    context 'when dispatcher itself raises an error' do
      let!(:channel) { create(:notification_channel, enabled: true) }

      it 'handles the error and marks trigger as failed' do
        allow(NotificationChannel).to receive(:enabled).and_raise(StandardError, 'Database error')

        expect { dispatcher.dispatch(alert, trigger) }.not_to raise_error

        expect(trigger.reload.notification_status).to eq('failed')
      end
    end
  end
end

