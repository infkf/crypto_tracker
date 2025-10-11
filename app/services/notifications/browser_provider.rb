module Notifications
  class BrowserProvider < BaseProvider
    # Send browser notification via Action Cable
    def send_notification(alert, trigger)
      return false unless available?

      begin
        notification_data = format_message(alert, trigger)
        
        # Broadcast to NotificationChannel
        ActionCable.server.broadcast(
          "notifications",
          {
            type: "alert",
            data: notification_data
          }
        )

        log_info "Browser notification sent for #{alert.symbol}"
        true
      rescue => e
        log_error "Failed to send browser notification", e
        false
      end
    end
  end
end

