require 'rails_helper'

RSpec.describe Api::NotificationChannelsController, type: :request do
  describe 'GET /api/notification_channels' do
    let!(:channels) { create_list(:notification_channel, 3) }

    it 'returns all notification channels' do
      get '/api/notification_channels'

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['channels'].size).to eq(3)
    end
  end

  describe 'GET /api/notification_channels/:id' do
    let(:channel) { create(:notification_channel) }

    it 'returns the channel' do
      get "/api/notification_channels/#{channel.id}"

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['channel']['id']).to eq(channel.id)
    end

    it 'returns 404 for non-existent channel' do
      get '/api/notification_channels/99999'

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'POST /api/notification_channels' do
    context 'with valid params' do
      let(:valid_params) do
        {
          notification_channel: {
            channel_type: 'browser',
            name: 'Test Channel',
            enabled: true
          }
        }
      end

      it 'creates a new channel' do
        expect {
          post '/api/notification_channels', params: valid_params
        }.to change(NotificationChannel, :count).by(1)

        expect(response).to have_http_status(:created)
      end
    end

    context 'with invalid params' do
      let(:invalid_params) do
        {
          notification_channel: {
            channel_type: 'invalid',
            name: ''
          }
        }
      end

      it 'returns errors' do
        post '/api/notification_channels', params: invalid_params

        expect(response).to have_http_status(:unprocessable_content)
        json = JSON.parse(response.body)
        expect(json['errors']).to be_present
      end
    end
  end

  describe 'PATCH /api/notification_channels/:id' do
    let(:channel) { create(:notification_channel) }

    context 'with valid params' do
      let(:update_params) do
        {
          notification_channel: {
            name: 'Updated Name'
          }
        }
      end

      it 'updates the channel' do
        patch "/api/notification_channels/#{channel.id}", params: update_params

        expect(response).to have_http_status(:success)
        expect(channel.reload.name).to eq('Updated Name')
      end
    end

    context 'with invalid params' do
      it 'returns errors' do
        patch "/api/notification_channels/#{channel.id}", params: {
          notification_channel: { name: '' }
        }

        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it 'returns 404 for non-existent channel' do
      patch '/api/notification_channels/99999', params: {
        notification_channel: { name: 'Test' }
      }

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'POST /api/notification_channels/:id/toggle' do
    let(:channel) { create(:notification_channel, enabled: true) }

    it 'toggles enabled from true to false' do
      expect {
        post "/api/notification_channels/#{channel.id}/toggle"
      }.to change { channel.reload.enabled }.from(true).to(false)

      expect(response).to have_http_status(:success)
    end

    it 'toggles enabled from false to true' do
      channel.update(enabled: false)

      expect {
        post "/api/notification_channels/#{channel.id}/toggle"
      }.to change { channel.reload.enabled }.from(false).to(true)

      expect(response).to have_http_status(:success)
    end

    it 'returns 404 for non-existent channel' do
      post '/api/notification_channels/99999/toggle'

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'DELETE /api/notification_channels/:id' do
    let!(:channel) { create(:notification_channel) }

    it 'deletes the channel' do
      expect {
        delete "/api/notification_channels/#{channel.id}"
      }.to change(NotificationChannel, :count).by(-1)

      expect(response).to have_http_status(:no_content)
    end

    it 'returns 404 for non-existent channel' do
      delete '/api/notification_channels/99999'

      expect(response).to have_http_status(:not_found)
    end
  end
end
