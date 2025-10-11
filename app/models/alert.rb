class Alert < ApplicationRecord
  has_many :alert_triggers, dependent: :destroy

  DIRECTIONS = %w[up down].freeze

  validates :symbol, presence: true, format: { with: /\A[A-Z]+\z/, message: "must be uppercase letters only" }
  validates :threshold_price, presence: true, numericality: { greater_than: 0 }
  validates :direction, presence: true, inclusion: { in: DIRECTIONS }
  validates :enabled, inclusion: { in: [true, false] }
  
  # Unique constraint: cannot have duplicate alerts with same symbol, threshold, and direction
  validates :symbol, uniqueness: { scope: [:threshold_price, :direction], message: "alert with this threshold and direction already exists" }

  scope :enabled, -> { where(enabled: true) }
  scope :for_symbol, ->(symbol) { where(symbol: symbol.upcase) }
  scope :up_direction, -> { where(direction: 'up') }
  scope :down_direction, -> { where(direction: 'down') }

  before_validation :normalize_symbol
  after_commit :notify_websocket_of_symbol_change

  # Check if the price crosses the threshold in the specified direction
  def should_trigger?(current_price)
    return false unless enabled?
    return false if current_price.nil?
    
    # Prevent rapid-fire duplicate triggers (idempotency)
    # Don't trigger again if triggered in the last 5 seconds
    if last_triggered_at && (Time.current - last_triggered_at) < 5
      return false
    end

    case direction
    when 'up'
      # Alert triggers when price goes UP and crosses threshold from below
      # last_price was below threshold, current_price is at or above threshold
      if last_price.nil?
        current_price >= threshold_price
      else
        last_price < threshold_price && current_price >= threshold_price
      end
    when 'down'
      # Alert triggers when price goes DOWN and crosses threshold from above
      # last_price was above threshold, current_price is at or below threshold
      if last_price.nil?
        current_price <= threshold_price
      else
        last_price > threshold_price && current_price <= threshold_price
      end
    else
      false
    end
  end

  # Record that the alert was triggered
  # Automatically disables the alert after triggering
  def record_trigger!(price)
    update!(
      last_triggered_at: Time.current, 
      last_price: price,
      enabled: false  # Auto-disable after trigger
    )
    alert_triggers.create!(triggered_at: Time.current, price: price, notification_status: 'pending')
  end

  # Update the last known price without triggering
  def update_last_price(price)
    update(last_price: price)
  end

  private

  def normalize_symbol
    self.symbol = symbol.upcase if symbol.present?
  end

  def notify_websocket_of_symbol_change
    # Notify WebSocket client to reload symbols when alerts change
    begin
      redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
      redis.publish("websocket:reload", "alert_changed")
    rescue => e
      Rails.logger.error "Failed to notify WebSocket of symbol change: #{e.message}"
    end
  end
end

