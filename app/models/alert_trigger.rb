class AlertTrigger < ApplicationRecord
  belongs_to :alert

  NOTIFICATION_STATUSES = %w[pending sent failed].freeze

  validates :triggered_at, presence: true
  validates :price, presence: true, numericality: { greater_than: 0 }
  validates :notification_status, presence: true, inclusion: { in: NOTIFICATION_STATUSES }

  scope :recent, -> { order(triggered_at: :desc) }
  scope :pending, -> { where(notification_status: 'pending') }
  scope :sent, -> { where(notification_status: 'sent') }
  scope :failed, -> { where(notification_status: 'failed') }

  def mark_as_sent!
    update!(notification_status: 'sent')
  end

  def mark_as_failed!
    update!(notification_status: 'failed')
  end
end

