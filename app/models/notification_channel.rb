class NotificationChannel < ApplicationRecord
  CHANNEL_TYPES = %w[browser log email telegram].freeze

  validates :channel_type, presence: true, inclusion: { in: CHANNEL_TYPES }
  validates :name, presence: true
  validates :enabled, inclusion: { in: [true, false] }
  
  validate :validate_channel_config

  scope :enabled, -> { where(enabled: true) }
  scope :of_type, ->(type) { where(channel_type: type) }

  # Get the appropriate notification provider instance for this channel
  def provider
    case channel_type
    when 'browser'
      Notifications::BrowserProvider.new(self)
    when 'log'
      Notifications::LogProvider.new(self)
    when 'email'
      # Future implementation
      raise NotImplementedError, "Email provider not yet implemented"
    when 'telegram'
      # Future implementation
      raise NotImplementedError, "Telegram provider not yet implemented"
    else
      raise ArgumentError, "Unknown channel type: #{channel_type}"
    end
  end

  private

  def validate_channel_config
    # Channel-specific configuration validation
    case channel_type
    when 'browser'
      # Browser channels don't need additional config
      true
    when 'log'
      # Log channels should have a log_path in config
      if config['log_path'].blank?
        errors.add(:config, "must include 'log_path' for log channels")
      end
    when 'email'
      # Email channels need recipient
      if config['recipient'].blank?
        errors.add(:config, "must include 'recipient' for email channels")
      end
    when 'telegram'
      # Telegram needs chat_id
      if config['chat_id'].blank?
        errors.add(:config, "must include 'chat_id' for telegram channels")
      end
    end
  end
end

