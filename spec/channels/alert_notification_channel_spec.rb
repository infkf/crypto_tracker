require 'rails_helper'

RSpec.describe AlertNotificationChannel, type: :channel do
  describe '#subscribed' do
    it 'subscribes to notifications stream' do
      subscribe

      expect(subscription).to be_confirmed
      expect(subscription).to have_stream_from('notifications')
    end
  end

  describe '#unsubscribed' do
    it 'handles unsubscribe' do
      subscribe
      expect { unsubscribe }.not_to raise_error
    end
  end

  describe 'streaming' do
    it 'streams from notifications channel' do
      subscribe

      # Verify the subscription is set up correctly
      expect(subscription).to be_confirmed
      expect(subscription.streams).to include('notifications')
    end
  end
end

