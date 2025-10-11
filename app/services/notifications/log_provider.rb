module Notifications
  class LogProvider < BaseProvider
    # Write notification to a log file
    def send_notification(alert, trigger)
      return false unless available?

      begin
        log_path = channel.config['log_path'] || Rails.root.join('log', 'alerts.log')
        notification_data = format_message(alert, trigger)
        
        # Ensure directory exists
        FileUtils.mkdir_p(File.dirname(log_path))
        
        # Write to log file
        File.open(log_path, 'a') do |f|
          f.puts "[#{Time.current.iso8601}] #{notification_data[:message]}"
          f.puts "  Alert ID: #{notification_data[:alert_id]}"
          f.puts "  Threshold: $#{notification_data[:threshold]}"
          f.puts "  Current Price: $#{notification_data[:current_price]}"
          f.puts "  Direction: #{notification_data[:direction]}"
          f.puts ""
        end

        log_info "Alert logged to #{log_path}"
        true
      rescue => e
        log_error "Failed to write to log file", e
        false
      end
    end
  end
end

