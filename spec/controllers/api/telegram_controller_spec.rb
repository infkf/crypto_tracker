require 'rails_helper'

RSpec.describe Api::TelegramController, type: :request do
  let(:client_double) do
    instance_double(
      Telegram::Client,
      configured?: true,
      bot_id: '123456',
      get_me: { 'ok' => true, 'result' => { 'id' => 999, 'username' => 'alert_bot', 'first_name' => 'AlertBot' } }
    )
  end

  let!(:telegram_channel) { create(:notification_channel, channel_type: 'telegram', enabled: false, config: {}) }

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

  describe 'GET /api/telegram' do
    it 'returns connection status' do
      get '/api/telegram'

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['bot']['username']).to eq('alert_bot')
      expect(json['connected']).to be(false)
    end
  end

  describe 'POST /api/telegram' do
    let(:auth_payload) do
      {
        'id' => '987654321',
        'first_name' => 'Alice',
        'username' => 'alice',
        'auth_date' => Time.current.to_i.to_s,
        'hash' => 'signature'
      }
    end

    before do
      allow(client_double).to receive(:verify_login!).and_return(auth_payload)
      allow(client_double).to receive(:send_message).and_return('ok' => true)
    end

    it 'stores chat id and enables channel' do
      post '/api/telegram', params: { telegram: auth_payload }

      expect(response).to have_http_status(:created)
      json = JSON.parse(response.body)
      expect(json['connected']).to be(true)
      expect(json['chat_id']).to eq('987654321')
      expect(telegram_channel.reload.enabled).to be(true)
    end
  end

  describe 'DELETE /api/telegram' do
    before do
      telegram_channel.update!(config: { 'chat_id' => '987654321' }, enabled: true)
    end

    it 'clears configuration' do
      delete '/api/telegram'

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['connected']).to be(false)
      expect(telegram_channel.reload.config).to be_empty
      expect(telegram_channel.enabled).to be(false)
    end
  end

  describe 'when bot token missing' do
    before do
      allow(client_double).to receive(:configured?).and_return(false)
    end

    it 'returns service unavailable' do
      get '/api/telegram'
      expect(response).to have_http_status(:service_unavailable)
    end
  end
end
