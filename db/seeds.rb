# Create default notification channels

puts "Creating default notification channels..."

# Browser notification channel
unless ::NotificationChannel.exists?(channel_type: 'browser')
  browser_channel = ::NotificationChannel.create!(
    channel_type: 'browser',
    name: 'Browser Notifications',
    config: {},
    enabled: true
  )
  puts "✓ Browser notification channel created: #{browser_channel.name}"
else
  puts "✓ Browser notification channel already exists"
end

# Log notification channel
unless ::NotificationChannel.exists?(channel_type: 'log')
  log_channel = ::NotificationChannel.create!(
    channel_type: 'log',
    name: 'Alert Log File',
    config: { 'log_path' => Rails.root.join('log', 'alerts.log').to_s },
    enabled: true
  )
  puts "✓ Log notification channel created: #{log_channel.name}"
else
  puts "✓ Log notification channel already exists"
end

# Telegram notification channel
unless ::NotificationChannel.exists?(channel_type: 'telegram')
  telegram_channel = ::NotificationChannel.create!(
    channel_type: 'telegram',
    name: 'Telegram Notifications',
    config: {},
    enabled: false
  )
  puts "✓ Telegram notification channel created: #{telegram_channel.name} (disabled until connected)"
else
  puts "✓ Telegram notification channel already exists"
end

puts "\n✓ Seed data loaded successfully!"
puts "You can now create alerts and receive notifications."
