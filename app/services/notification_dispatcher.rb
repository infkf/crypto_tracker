class NotificationDispatcher
  # Dispatch notifications to all enabled channels
  def dispatch(alert, trigger)
    channels = NotificationChannel.enabled
    
    if channels.empty?
      Rails.logger.warn "No enabled notification channels found"
      trigger.mark_as_failed!
      return
    end

    results = []
    
    channels.each do |channel|
      begin
        provider = channel.provider
        success = provider.send_notification(alert, trigger)
        results << success
        
        Rails.logger.info "Notification via #{channel.channel_type} (#{channel.name}): #{success ? 'SUCCESS' : 'FAILED'}"
      rescue => e
        Rails.logger.error "Error sending notification via #{channel.channel_type}: #{e.message}"
        Rails.logger.error e.backtrace.join("\n")
        results << false
      end
    end

    # Mark trigger as sent if at least one notification succeeded
    if results.any?
      trigger.mark_as_sent!
    else
      trigger.mark_as_failed!
    end
  rescue => e
    Rails.logger.error "Error in NotificationDispatcher: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")
    trigger.mark_as_failed! if trigger
  end
end

