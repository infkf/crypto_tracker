require 'rails_helper'

RSpec.describe Notifications::TelegramProvider do
  let(:channel) { create(:notification_channel, :telegram_channel, config: { 'chat_id' => '12345' }) }
  let(:provider) { described_class.new(channel) }
  let(:client_double) { instance_double(Telegram::Client) }

  around do |example|
    original = ENV['TELEGRAM_BOT_TOKEN']
    ENV['TELEGRAM_BOT_TOKEN'] = '123456:ABCDEF'
    example.run
  ensure
    ENV['TELEGRAM_BOT_TOKEN'] = original
  end

  before do
    allow(Telegram::Client).to receive(:new).and_return(client_double)
  end

  describe '#available?' do
    it 'returns true when channel is enabled and chat_id present' do
      expect(provider.available?).to be(true)
    end

    it 'returns false without chat_id' do
      channel.config.delete('chat_id')
      expect(provider.available?).to be(false)
    end

    it 'returns false without token' do
      ENV['TELEGRAM_BOT_TOKEN'] = ''
      expect(provider.available?).to be(false)
    end
  end

  describe '#send_notification' do
    let(:alert) { create(:alert) }
    let(:trigger) { create(:alert_trigger, alert: alert) }

    it 'sends formatted message via Telegram client' do
      expect(client_double).to receive(:send_message).with(hash_including(chat_id: '12345')).and_return('ok' => true)
      expect(provider.send_notification(alert, trigger)).to be(true)
    end

    it 'returns false when Telegram API reports failure' do
      expect(client_double).to receive(:send_message).and_return('ok' => false, 'description' => 'error')
      expect(provider.send_notification(alert, trigger)).to be(false)
    end
  end

  describe '#send_test_message' do
    it 'sends a test message' do
      expect(client_double).to receive(:send_message).with(hash_including(chat_id: '12345')).and_return('ok' => true)
      expect(provider.send_test_message).to be(true)
    end
  end
end
