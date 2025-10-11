require 'rails_helper'

RSpec.describe Api::AlertsController, type: :request do
  describe 'GET /api/alerts' do
    let!(:alerts) { create_list(:alert, 3) }

    it 'returns all alerts' do
      get '/api/alerts'

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['alerts'].size).to eq(3)
    end

    it 'includes alert details' do
      get '/api/alerts'

      json = JSON.parse(response.body)
      first_alert = json['alerts'].first
      expect(first_alert).to have_key('id')
      expect(first_alert).to have_key('symbol')
      expect(first_alert).to have_key('threshold_price')
      expect(first_alert).to have_key('direction')
      expect(first_alert).to have_key('enabled')
      expect(first_alert).to have_key('trigger_count')
    end

    it 'orders alerts by created_at descending' do
      get '/api/alerts'

      json = JSON.parse(response.body)
      alert_ids = json['alerts'].map { |a| a['id'] }
      expect(alert_ids).to eq(Alert.order(created_at: :desc).pluck(:id))
    end
  end

  describe 'GET /api/alerts/:id' do
    let!(:alert) { create(:alert) }

    it 'returns the alert' do
      get "/api/alerts/#{alert.id}"

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['alert']['id']).to eq(alert.id)
    end

    it 'returns 404 for non-existent alert' do
      get '/api/alerts/99999'

      expect(response).to have_http_status(:not_found)
      json = JSON.parse(response.body)
      expect(json['error']).to eq('Alert not found')
    end
  end

  describe 'POST /api/alerts' do
    context 'with valid params' do
      let(:valid_params) do
        {
          alert: {
            symbol: 'ETHUSDT',
            threshold_price: 3000,
            direction: 'up',
            enabled: true
          }
        }
      end

      it 'creates a new alert' do
        expect {
          post '/api/alerts', params: valid_params
        }.to change(Alert, :count).by(1)

        expect(response).to have_http_status(:created)
      end

      it 'returns alert JSON with all fields' do
        post '/api/alerts', params: valid_params

        json = JSON.parse(response.body)
        alert_data = json['alert']
        expect(alert_data['symbol']).to eq('ETHUSDT')
        expect(alert_data['threshold_price']).to eq(3000)
        expect(alert_data['direction']).to eq('up')
        expect(alert_data['enabled']).to be true
        expect(alert_data['trigger_count']).to eq(0)
      end
    end

    context 'with invalid params' do
      let(:invalid_params) do
        {
          alert: {
            symbol: 'invalid',
            threshold_price: -100,
            direction: 'sideways'
          }
        }
      end

      it 'returns errors' do
        post '/api/alerts', params: invalid_params

        expect(response).to have_http_status(:unprocessable_content)
        json = JSON.parse(response.body)
        expect(json['errors']).to be_present
      end

      it 'does not create alert' do
        expect {
          post '/api/alerts', params: invalid_params
        }.not_to change(Alert, :count)
      end
    end

    context 'with duplicate alert' do
      let!(:existing) { create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up') }

      it 'returns validation error' do
        post '/api/alerts', params: {
          alert: {
            symbol: 'BTCUSDT',
            threshold_price: 45000,
            direction: 'up'
          }
        }

        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end


  describe 'PATCH /api/alerts/:id' do
    let!(:alert) { create(:alert, enabled: true) }

    context 'with valid params' do
      it 'updates the alert' do
        patch "/api/alerts/#{alert.id}", params: {
          alert: { threshold_price: 50000 }
        }

        expect(response).to have_http_status(:success)
        expect(alert.reload.threshold_price.to_f).to eq(50000)
      end

      it 'allows toggling enabled status' do
        patch "/api/alerts/#{alert.id}", params: {
          alert: { enabled: false }
        }

        expect(response).to have_http_status(:success)
        expect(alert.reload.enabled).to be false
      end
    end

    context 'with invalid params' do
      it 'returns errors' do
        patch "/api/alerts/#{alert.id}", params: {
          alert: { threshold_price: -100 }
        }

        expect(response).to have_http_status(:unprocessable_content)
      end
    end
  end

  describe 'DELETE /api/alerts/:id' do
    let!(:alert) { create(:alert) }

    it 'deletes the alert' do
      expect {
        delete "/api/alerts/#{alert.id}"
      }.to change(Alert, :count).by(-1)

      expect(response).to have_http_status(:no_content)
    end

    it 'returns 404 for non-existent alert' do
      delete '/api/alerts/99999'

      expect(response).to have_http_status(:not_found)
      json = JSON.parse(response.body)
      expect(json['error']).to eq('Alert not found')
    end

    it 'deletes associated triggers' do
      create(:alert_trigger, alert: alert)

      expect {
        delete "/api/alerts/#{alert.id}"
      }.to change(AlertTrigger, :count).by(-1)
    end
  end
end
