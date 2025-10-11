require 'rails_helper'

RSpec.describe PagesController, type: :request do
  describe 'GET /' do
    it 'returns successful response' do
      get '/'

      expect(response).to have_http_status(:success)
    end

    it 'contains the root element for React app' do
      get '/'

      expect(response.body).to include('root')
    end
  end
end

