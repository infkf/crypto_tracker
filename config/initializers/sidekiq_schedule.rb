# Schedule recurring jobs after Rails initializes

Rails.application.config.after_initialize do
  # Only start in development and production, not in test
  unless Rails.env.test?
    # Start WebSocket health check job (runs every 30 seconds)
    WebsocketHealthCheckJob.perform_later
  end
end

