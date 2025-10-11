require 'rails_helper'

RSpec.describe NotificationChannel, type: :model do
  describe 'validations' do
    it { should validate_presence_of(:channel_type) }
    it { should validate_presence_of(:name) }
    it { should validate_inclusion_of(:channel_type).in_array(%w[browser log email telegram]) }

    context 'config validation' do
      it 'validates log channel requires log_path' do
        channel = build(:notification_channel, :log_channel, config: {})
        expect(channel).not_to be_valid
        expect(channel.errors[:config]).to include("must include 'log_path' for log channels")
      end

      it 'validates email channel requires recipient' do
        channel = build(:notification_channel, :email_channel, config: {})
        expect(channel).not_to be_valid
        expect(channel.errors[:config]).to include("must include 'recipient' for email channels")
      end

      it 'allows browser channel without config' do
        channel = build(:notification_channel, channel_type: 'browser', config: {})
        expect(channel).to be_valid
      end
    end
  end

  describe 'scopes' do
    let!(:enabled_channel) { create(:notification_channel, enabled: true) }
    let!(:disabled_channel) { create(:notification_channel, :disabled) }

    it 'returns enabled channels' do
      expect(NotificationChannel.enabled).to include(enabled_channel)
      expect(NotificationChannel.enabled).not_to include(disabled_channel)
    end
  end

  describe '#provider' do
    it 'returns BrowserProvider for browser channel' do
      channel = create(:notification_channel, channel_type: 'browser')
      expect(channel.provider).to be_a(Notifications::BrowserProvider)
    end

    it 'returns LogProvider for log channel' do
      channel = create(:notification_channel, :log_channel)
      expect(channel.provider).to be_a(Notifications::LogProvider)
    end
  end
end

