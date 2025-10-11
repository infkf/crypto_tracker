# Start the price update subscriber after Rails initializes
# Subscribes to Redis pub/sub and triggers alert checks

Rails.application.config.after_initialize do
  unless Rails.env.test?
    PriceUpdateSubscriber.start
  end
end

