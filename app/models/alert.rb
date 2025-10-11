class Alert < ApplicationRecord
  has_many :alert_triggers, dependent: :destroy

  DIRECTIONS = %w[up down].freeze

  validates :symbol, presence: true, format: { with: /\A[A-Z]+\z/, message: "must be uppercase letters only" }
  validates :threshold_price, presence: true, numericality: { greater_than: 0 }
  validates :direction, presence: true, inclusion: { in: DIRECTIONS }
  validates :enabled, inclusion: { in: [ true, false ] }

  # Unique constraint: cannot have duplicate alerts with same symbol, threshold, and direction
  validates :symbol, uniqueness: { scope: [ :threshold_price, :direction ], message: "alert with this threshold and direction already exists" }

  scope :enabled, -> { where(enabled: true) }
  scope :for_symbol, ->(symbol) { where(symbol: symbol.upcase) }
  scope :up_direction, -> { where(direction: "up") }
  scope :down_direction, -> { where(direction: "down") }

  before_validation :normalize_symbol
  after_commit :notify_websocket_of_symbol_change, on: [ :create, :destroy ]
  after_commit :notify_websocket_if_symbol_affected, on: :update
  after_destroy :cleanup_redis_keys

  # Check if the price crosses the threshold in the specified direction
  # Reads last_price from Redis (in-memory) instead of database
  def should_trigger?(current_price)
    return false unless enabled?
    return false if current_price.nil?

    # Prevent rapid-fire duplicate triggers (idempotency)
    # Don't trigger again if triggered in the last 5 seconds
    if last_triggered_at && (Time.current - last_triggered_at) < 5
      return false
    end

    # Get last price from Redis (in-memory cache)
    cached_last_price = get_last_price_from_redis

    # Need a baseline price to detect crossing - first price update establishes the reference
    return false if cached_last_price.nil?

    case direction
    when "up"
      # Alert triggers when price goes UP and crosses threshold from below
      # last_price was below threshold, current_price is at or above threshold
      cached_last_price < threshold_price && current_price >= threshold_price
    when "down"
      # Alert triggers when price goes DOWN and crosses threshold from above
      # last_price was above threshold, current_price is at or below threshold
      cached_last_price > threshold_price && current_price <= threshold_price
    else
      false
    end
  end

  # Record that the alert was triggered
  # Alert remains enabled and can trigger again on next crossing
  def record_trigger!(price)
    update!(
      last_triggered_at: Time.current,
      last_price: price
    )
    
    # Update Redis cache with trigger price to prevent immediate retriggering
    set_last_price_in_redis(price)
    
    alert_triggers.create!(triggered_at: Time.current, price: price, notification_status: "pending")
  end

  # Update the last known price in Redis (in-memory cache)
  # This avoids writing to the database on every price tick
  def update_last_price(price)
    set_last_price_in_redis(price)
  end

  # Redis helper methods for tracking last_price in-memory
  def get_last_price_from_redis
    redis_connection do |redis|
      value = redis.get(redis_key_for_last_price)
      value ? BigDecimal(value) : nil
    end
  rescue => e
    Rails.logger.error "Failed to get last_price from Redis for alert #{id}: #{e.message}"
    nil
  end

  def set_last_price_in_redis(price)
    redis_connection do |redis|
      # Store with 24-hour expiration as a safety measure
      redis.setex(redis_key_for_last_price, 86400, price.to_s)
    end
  rescue => e
    Rails.logger.error "Failed to set last_price in Redis for alert #{id}: #{e.message}"
  end

  private

  def redis_key_for_last_price
    "alert:#{id}:last_price"
  end

  def redis_connection
    redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))
    yield redis
  ensure
    redis&.close
  end

  def normalize_symbol
    self.symbol = symbol.upcase if symbol.present?
  end

  def notify_websocket_of_symbol_change
    # Notify WebSocket client to reload symbols when alerts are created/destroyed
    redis_connection do |redis|
      redis.publish("websocket:reload", "alert_changed")
    end
  rescue => e
    Rails.logger.error "Failed to notify WebSocket of symbol change: #{e.message}"
  end

  def notify_websocket_if_symbol_affected
    # Only notify if symbol or enabled status changed
    # This prevents flooding Redis with notifications on irrelevant updates
    # (e.g., last_triggered_at, threshold_price changes)
    if saved_change_to_symbol? || saved_change_to_enabled?
      notify_websocket_of_symbol_change
    end
  end

  def cleanup_redis_keys
    # Clean up Redis keys when alert is deleted
    redis_connection do |redis|
      redis.del(redis_key_for_last_price)
    end
  rescue => e
    Rails.logger.error "Failed to cleanup Redis keys for alert #{id}: #{e.message}"
  end
end
