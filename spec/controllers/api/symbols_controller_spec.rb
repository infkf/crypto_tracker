require 'rails_helper'

RSpec.describe Api::SymbolsController, type: :request do
  describe 'GET /api/symbols' do
    it 'returns list of available symbols' do
      get '/api/symbols'

      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['symbols']).to be_an(Array)
      expect(json['symbols']).to include('BTCUSDT', 'ETHUSDT')
    end

    context 'when config file is missing' do
      before do
        allow(YAML).to receive(:load_file).and_raise(Errno::ENOENT)
      end

      it 'returns fallback symbols' do
        get '/api/symbols'

        expect(response).to have_http_status(:success)
        json = JSON.parse(response.body)
        expect(json['symbols']).to be_an(Array)
        expect(json['symbols'].size).to be > 0
      end
    end
  end
end

