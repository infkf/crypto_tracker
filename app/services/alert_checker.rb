class AlertChecker
  # Check all alerts for a given symbol and price
  def self.check(symbol, price)
    new.check(symbol, price)
  end

  def check(symbol, price)
    alerts = Alert.enabled.for_symbol(symbol)
    
    alerts.each do |alert|
      check_alert(alert, price)
    end
  end

  private

  def check_alert(alert, current_price)
    # Use database locking to prevent race conditions
    Alert.transaction do
      alert.lock!
      alert.reload
      
      if alert.should_trigger?(current_price)
        Rails.logger.info "Alert triggered: #{alert.symbol} #{alert.direction} #{alert.threshold_price} (current: #{current_price})"
        
        trigger = alert.record_trigger!(current_price)
        NotificationDispatcher.new.dispatch(alert, trigger)
      else
        alert.update_last_price(current_price)
      end
    end
  rescue => e
    Rails.logger.error "Error checking alert #{alert.id}: #{e.message}"
  end
end

