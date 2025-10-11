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

        expect(response).to have_http_status(:unprocessable_entity)
        json = JSON.parse(response.body)
        expect(json['errors']).to be_present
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

        expect(response).to have_http_status(:unprocessable_entity)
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
  end
end
