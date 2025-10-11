require "time"

module Notifications
  class TelegramProvider < BaseProvider
    def available?
      super && bot_token.present? && chat_id.present?
    end

    def send_notification(alert, trigger)
      unless available?
        log_error "Telegram provider not available - missing token or chat_id"
        return false
      end

      notification_data = format_message(alert, trigger)
      message = build_message(notification_data)

      response = client.send_message(
        chat_id: chat_id,
        text: message,
        disable_web_page_preview: true
      )

      if response["ok"]
        log_info "Telegram notification sent for #{alert.symbol}"
        true
      else
        log_error "Failed to send Telegram message: #{response['description']}"
        false
      end
    rescue => e
      log_error "Error sending Telegram notification", e
      false
    end

    def send_test_message
      return false unless available?

      response = client.send_message(
        chat_id: chat_id,
        text: "✅ Telegram notifications connected! You'll receive crypto alerts here.",
        disable_web_page_preview: true
      )

      response["ok"]
    rescue => e
      log_error "Error sending Telegram test message", e
      false
    end

    private

    def build_message(data)
      <<~TEXT.strip
        #{data[:title]}
        #{data[:message]}

        • Threshold: $#{format('%.2f', data[:threshold])}
        • Current Price: $#{format('%.2f', data[:current_price])}
        • Triggered At: #{Time.iso8601(data[:triggered_at]).utc}
      TEXT
    end

    def chat_id
      channel.config["chat_id"]
    end

    def bot_token
      ENV["TELEGRAM_BOT_TOKEN"].to_s
    end

    def client
      @client ||= ::Telegram::Client.new(bot_token: bot_token)
    end
  end
end
