require 'rails_helper'

RSpec.describe NotificationChannel, type: :model do
  describe 'validations' do
    it { should validate_presence_of(:channel_type) }
    it { should validate_presence_of(:name) }
    it { should validate_inclusion_of(:channel_type).in_array(%w[browser log email telegram]) }

    context 'config validation' do
      it 'validates log channel requires log_path' do
        channel = build(:notification_channel, channel_type: 'log', config: {})
        expect(channel).not_to be_valid
        expect(channel.errors[:config]).to include("must include 'log_path' for log channels")
      end

      it 'validates log channel accepts log_path' do
        channel = build(:notification_channel, :log_channel)
        expect(channel).to be_valid
      end

      it 'validates email channel requires recipient' do
        channel = build(:notification_channel, channel_type: 'email', config: {})
        expect(channel).not_to be_valid
        expect(channel.errors[:config]).to include("must include 'recipient' for email channels")
      end

      it 'validates email channel accepts recipient' do
        channel = build(:notification_channel, :email_channel)
        expect(channel).to be_valid
      end

      it 'allows disabled telegram channel without chat_id' do
        channel = build(:notification_channel, channel_type: 'telegram', config: {}, enabled: false)
        expect(channel).to be_valid
      end

      it 'validates enabled telegram channel requires chat_id' do
        channel = build(:notification_channel, channel_type: 'telegram', config: {}, enabled: true)
        expect(channel).not_to be_valid
        expect(channel.errors[:config]).to include("must include 'chat_id' for telegram channels")
      end

      it 'validates telegram channel accepts chat_id' do
        channel = build(:notification_channel, :telegram_channel)
        expect(channel).to be_valid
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

    describe '.enabled' do
      it 'returns enabled channels' do
        expect(NotificationChannel.enabled).to include(enabled_channel)
        expect(NotificationChannel.enabled).not_to include(disabled_channel)
      end
    end

    describe '.of_type' do
      let!(:browser_channel) { create(:notification_channel, channel_type: 'browser') }
      let!(:log_channel) { create(:notification_channel, :log_channel) }

      it 'returns channels of specified type' do
        expect(NotificationChannel.of_type('browser')).to include(browser_channel)
        expect(NotificationChannel.of_type('browser')).not_to include(log_channel)
        expect(NotificationChannel.of_type('log')).to include(log_channel)
        expect(NotificationChannel.of_type('log')).not_to include(browser_channel)
      end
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

    it 'raises NotImplementedError for email channel' do
      channel = create(:notification_channel, :email_channel)
      expect { channel.provider }.to raise_error(NotImplementedError, /Email provider not yet implemented/)
    end

    it 'returns TelegramProvider for telegram channel' do
      channel = create(:notification_channel, :telegram_channel)
      expect(channel.provider).to be_a(Notifications::TelegramProvider)
    end

    it 'raises ArgumentError for unknown channel type' do
      channel = build(:notification_channel, channel_type: 'unknown')
      channel.save(validate: false)
      
      expect { channel.provider }.to raise_error(ArgumentError, /Unknown channel type/)
    end
  end
end
