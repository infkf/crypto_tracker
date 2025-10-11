require 'rails_helper'

RSpec.describe Telegram::Client do
  subject(:client) { described_class.new(bot_token: bot_token) }

  let(:bot_token) { '123456:ABCDEF' }

  describe '#configured?' do
    it 'returns true when bot token is present' do
      expect(client.configured?).to be(true)
    end

    it 'returns false when bot token is blank' do
      expect(described_class.new(bot_token: nil).configured?).to be(false)
    end
  end

  describe '#bot_id' do
    it 'extracts id from token' do
      expect(client.bot_id).to eq('123456')
    end
  end

  describe '#verify_login!' do
    let(:auth_date) { Time.current.to_i.to_s }
    let(:data) do
      {
        'id' => '987654321',
        'first_name' => 'Alice',
        'username' => 'alice',
        'auth_date' => auth_date
      }
    end

    def signature_for(payload)
      data_check_string = payload.sort.map { |k, v| "#{k}=#{v}" }.join("\n")
      secret_key = OpenSSL::Digest::SHA256.digest(bot_token)
      OpenSSL::HMAC.hexdigest('sha256', secret_key, data_check_string)
    end

    it 'returns the data when signature is valid' do
      signed = data.merge('hash' => signature_for(data))
      expect(client.verify_login!(signed)).to eq(signed)
    end

    it 'raises error when signature is invalid' do
      invalid = data.merge('hash' => 'invalid')
      expect { client.verify_login!(invalid) }.to raise_error(ArgumentError, /Invalid Telegram authorization/)
    end

    it 'raises error when authorization is expired' do
      old_data = data.merge('auth_date' => 3.days.ago.to_i.to_s)
      signed = old_data.merge('hash' => signature_for(old_data.except('hash')))
      expect { client.verify_login!(signed) }.to raise_error(ArgumentError, /authorization expired/)
    end

    it 'raises error when token missing' do
      expect { described_class.new(bot_token: nil).verify_login!(data) }.to raise_error(ArgumentError)
    end
  end
end
