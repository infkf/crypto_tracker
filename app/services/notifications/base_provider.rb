module Notifications
  class BaseProvider
    attr_reader :channel

    def initialize(channel)
      @channel = channel
    end

    # Send notification about an alert trigger
    # Must be implemented by subclasses
    def send_notification(alert, trigger)
      raise NotImplementedError, "#{self.class} must implement #send_notification"
    end

    # Check if this provider is available and configured correctly
    def available?
      channel.enabled?
    end

    protected

    def format_message(alert, trigger)
      direction_emoji = alert.direction == 'up' ? '📈' : '📉'
      
      {
        title: "#{direction_emoji} Crypto Alert: #{alert.symbol}",
        message: "#{alert.symbol} crossed #{alert.direction.upcase} through $#{alert.threshold_price}. Current price: $#{trigger.price}",
        alert_id: alert.id,
        symbol: alert.symbol,
        direction: alert.direction,
        threshold: alert.threshold_price.to_f,
        current_price: trigger.price.to_f,
        triggered_at: trigger.triggered_at.iso8601
      }
    end

    def log_error(message, error = nil)
      Rails.logger.error "[#{self.class.name}] #{message}"
      Rails.logger.error error.full_message if error
    end

    def log_info(message)
      Rails.logger.info "[#{self.class.name}] #{message}"
    end
  end
end

