require "json"
require "net/http"
require "openssl"
require "time"

module Telegram
  class Client
    TELEGRAM_API_BASE = "https://api.telegram.org".freeze

    attr_reader :bot_token

    def initialize(bot_token: ENV["TELEGRAM_BOT_TOKEN"])
      @bot_token = bot_token.to_s
    end

    def configured?
      bot_token.present?
    end

    def bot_id
      return if bot_token.blank?

      bot_token.split(":").first
    end

    def verify_login!(auth_data)
      raise ArgumentError, "Telegram bot token not configured" if bot_token.blank?

      data = auth_data.transform_keys(&:to_s)
      provided_hash = data.delete("hash")
      raise ArgumentError, "Missing Telegram hash" if provided_hash.blank?

      auth_date = data["auth_date"].to_i
      if auth_date.zero? || Time.at(auth_date) < 1.day.ago
        raise ArgumentError, "Telegram authorization expired"
      end

      data_check_string = data.sort.map { |k, v| "#{k}=#{v}" }.join("\n")
      secret_key = OpenSSL::Digest::SHA256.digest(bot_token)
      computed_hash = OpenSSL::HMAC.hexdigest("sha256", secret_key, data_check_string)

      unless ActiveSupport::SecurityUtils.secure_compare(computed_hash, provided_hash)
        raise ArgumentError, "Invalid Telegram authorization"
      end

      auth_data
    end

    def get_me
      request("getMe")
    end

    def send_message(chat_id:, text:, **options)
      payload = { chat_id: chat_id, text: text }.merge(options)
      request("sendMessage", payload)
    end

    private

    def request(method, payload = nil)
      raise ArgumentError, "Telegram bot token not configured" if bot_token.blank?

      uri = URI.parse("#{TELEGRAM_API_BASE}/bot#{bot_token}/#{method}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"

      response = if payload
        request = Net::HTTP::Post.new(uri.request_uri, "Content-Type" => "application/json")
        request.body = payload.to_json
        http.request(request)
      else
        request = Net::HTTP::Get.new(uri.request_uri)
        http.request(request)
      end

      JSON.parse(response.body)
    rescue JSON::ParserError
      { "ok" => false, "description" => "Invalid JSON response" }
    end
  end
end
