class AlertNotificationChannel < ApplicationCable::Channel
  def subscribed
    # Subscribe to notifications stream
    stream_from "notifications"
  end

  def unsubscribed
    # Any cleanup needed when channel is unsubscribed
  end
end

