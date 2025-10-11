Sidekiq.configure_server do |config|
  config.redis = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }

  # Store subscriber instance for graceful shutdown
  @price_subscriber = nil

  # Start the price update subscriber when Sidekiq starts
  config.on(:startup) do
    Rails.logger.info "Sidekiq startup: Starting Price Update Subscriber"
    @price_subscriber = PriceUpdateSubscriber.new
    @price_subscriber.start
  end

  # Stop the price update subscriber gracefully when Sidekiq shuts down
  config.on(:quiet) do
    Rails.logger.info "Sidekiq quiet: Stopping Price Update Subscriber"
    @price_subscriber&.stop
  end

  config.on(:shutdown) do
    Rails.logger.info "Sidekiq shutdown: Ensuring Price Update Subscriber is stopped"
    @price_subscriber&.stop
  end
end

Sidekiq.configure_client do |config|
  config.redis = { url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0") }
end

