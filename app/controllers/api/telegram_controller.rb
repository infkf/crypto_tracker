module Api
  class TelegramController < ApplicationController
    before_action :ensure_bot_configured

    def show
      render json: status_payload
    rescue => e
      Rails.logger.error("Failed to fetch Telegram status: #{e.message}")
      render json: status_payload.merge(error: e.message), status: :internal_server_error
    end

    def create
      channel = telegram_channel
      client.verify_login!(telegram_params.to_h)

      channel.update!(
        config: channel.config.merge(connection_payload),
        enabled: true
      )

      channel.provider.send_test_message

      render json: status_payload, status: :created
    rescue ActiveRecord::RecordInvalid => e
      render json: { error: e.record.errors.full_messages.to_sentence }, status: :unprocessable_entity
    rescue ArgumentError => e
      render json: { error: e.message }, status: :unprocessable_entity
    rescue => e
      Rails.logger.error("Telegram connect failed: #{e.message}")
      render json: { error: "Failed to connect Telegram" }, status: :internal_server_error
    end

    def destroy
      channel = telegram_channel
      channel.update!(config: {}, enabled: false)

      render json: status_payload
    rescue => e
      Rails.logger.error("Telegram disconnect failed: #{e.message}")
      render json: { error: "Failed to disconnect Telegram" }, status: :internal_server_error
    end

    private

    def ensure_bot_configured
      unless client.configured?
        render json: { error: "TELEGRAM_BOT_TOKEN is not configured" }, status: :service_unavailable
      end
    end

    def status_payload
      channel = telegram_channel
      config = channel.config

      bot_response = client.get_me
      bot_data = bot_response["ok"] ? bot_response.fetch("result", {}) : {}

      {
        channel_id: channel.id,
        connected: config["chat_id"].present?,
        enabled: channel.enabled?,
        chat_id: config["chat_id"],
        username: config["username"],
        first_name: config["first_name"],
        last_name: config["last_name"],
        connected_at: config["connected_at"],
        bot: bot_response["ok"] ? bot_data.slice("id", "username", "first_name") : nil,
        bot_error: bot_response["ok"] ? nil : bot_response["description"],
        bot_id: client.bot_id
      }
    end

    def connection_payload
      data = telegram_params.to_h

      {
        "chat_id" => data.fetch("id").to_s,
        "username" => data["username"],
        "first_name" => data["first_name"],
        "last_name" => data["last_name"],
        "photo_url" => data["photo_url"],
        "auth_date" => data["auth_date"],
        "connected_at" => Time.current.iso8601
      }
    end

    def telegram_params
      params.require(:telegram).permit(:id, :first_name, :last_name, :username, :photo_url, :auth_date, :hash)
    end

    def telegram_channel
      NotificationChannel.of_type("telegram").first_or_create!(
        name: "Telegram Notifications",
        config: {},
        enabled: false
      )
    end

    def client
      @client ||= ::Telegram::Client.new
    end
  end
end
