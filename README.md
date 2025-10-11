# Crypto Alert Service

A real-time cryptocurrency price alert system with WebSocket monitoring and extensible notification channels.

## Overview

This application monitors cryptocurrency prices via Binance WebSocket API and sends notifications when prices cross user-defined thresholds. The system features a pluggable notification architecture, allowing easy addition of new notification methods.

## Features

- Real-time price monitoring via Binance WebSocket API
- Configurable price alerts with up/down direction
- Extensible notification system (browser notifications, log files)
- Enable/disable alerts without deletion
- Alert trigger history and audit logging
- React-based web interface with live updates

## Technology Stack

**Backend:**
- Ruby on Rails 8.0
- Sidekiq 7.0 (background jobs)
- Redis 5.0 (pub/sub, caching)
- PostgreSQL (database)
- EventMachine + Faye-WebSocket (Binance WebSocket client)
- Action Cable (real-time browser updates)

**Frontend:**
- React 18
- Bun (package manager and bundler)
- Action Cable Client

## Prerequisites

- Ruby 3.x
- Bun 1.x (`curl -fsSL https://bun.sh/install | bash`)
- PostgreSQL
- Redis
- Foreman (auto-installed by `bin/dev`)

## Installation

```bash
# Install dependencies
bundle install
bun install

# Setup database
rails db:create
rails db:migrate
rails db:seed

# Build frontend assets
bun run build
bun run build:css
```

Or use the automated setup script:

```bash
./bin/setup-all
```

## Running the Application

Start Redis in a separate terminal:

```bash
redis-server
```

Start all application services:

```bash
./bin/dev
```

This command starts five processes:
1. Rails server (port 3000)
2. Bun JavaScript watcher
3. Bun CSS watcher
4. Sidekiq worker
5. Binance WebSocket client

Access the application at `http://localhost:3000`

## Usage

### Creating Alerts

1. Navigate to the Alerts tab
2. Click "New Alert"
3. Configure:
   - Symbol (e.g., BTCUSDT, ETHUSDT)
   - Threshold price
   - Direction: "up" (alert when price crosses above) or "down" (alert when price crosses below)
   - Enable/disable status
4. Submit the form

**Important:** Alerts are one-shot and automatically disable after triggering. Create a new alert if you want to be notified again.

### Managing Notification Channels

1. Navigate to Settings tab
2. Browser notifications are automatically requested on first visit
3. Toggle notification channels on/off as needed

Default channels:
- **Browser Notifications**: Real-time push notifications via Action Cable
- **Log File**: Writes to `log/alerts.log`

## Architecture

### System Components

**WebSocket Client** (`lib/binance_websocket_client.rb`)
- Maintains persistent connection to Binance WebSocket API
- Subscribes to ticker streams for symbols with active alerts
- Dynamically reloads symbols when alerts are created/deleted (immediate)
- Publishes price updates to Redis pub/sub
- Publishes heartbeat to Redis every 30 seconds
- Auto-reconnects on connection loss
- Managed by Foreman (auto-restart on crash)

**Background Jobs**
- `WebsocketHealthCheckJob`: Monitors WebSocket process health, kills and restarts stale processes (runs every 30s)

**Services**
- `PriceUpdateSubscriber`: Subscribes to Redis pub/sub, broadcasts to Action Cable
- `AlertChecker`: Checks alerts against price updates, triggers notifications
- `NotificationDispatcher`: Routes notifications to enabled channels

**Notification Providers**
- `Notifications::BaseProvider`: Abstract base class for providers
- `Notifications::BrowserProvider`: Sends via Action Cable to browser
- `Notifications::LogProvider`: Writes to log file

**API Endpoints**
- `POST /api/alerts`: Create alert
- `GET /api/alerts`: List alerts
- `PATCH /api/alerts/:id`: Update alert
- `DELETE /api/alerts/:id`: Delete alert
- `GET /api/notification_channels`: List notification channels
- `POST /api/notification_channels/:id/toggle`: Enable/disable channel
- `GET /api/prices`: Get current prices for monitored symbols
- `GET /api/prices/:id`: Get price for specific symbol
- `GET /api/symbols`: List available symbols

**Action Cable Channels**
- `PriceChannel`: Broadcasts real-time price updates
- `AlertNotificationChannel`: Sends alert notifications to browser

### Data Flow

```
Binance WebSocket API
  → WebSocket Client (lib/binance_websocket_client.rb)
  → Redis Pub/Sub (crypto_prices channel)
  → PriceUpdateSubscriber (app/services/price_update_subscriber.rb)
  → AlertCheckerJob (Sidekiq)
  → NotificationDispatcher
  → Notification Providers (Browser, Log, etc.)
  → Action Cable → Browser
```

### Alert Trigger Logic

Alerts trigger when price crosses the threshold in the specified direction:

- **Up direction**: Alert fires when `last_price < threshold AND current_price >= threshold`
- **Down direction**: Alert fires when `last_price > threshold AND current_price <= threshold`

The system tracks `last_price` to ensure proper crossing detection rather than simple threshold comparisons.

**One-shot alerts:** After an alert triggers, it is automatically disabled and will not fire again. The alert remains visible in the UI with its trigger history. Users cannot re-enable triggered alerts but can create new alerts with the same or different thresholds.

## Database Schema

**alerts**
- `symbol` (string, not null): Cryptocurrency symbol (e.g., BTCUSDT)
- `threshold_price` (decimal, not null): Price threshold
- `direction` (string, not null): "up" or "down"
- `enabled` (boolean, default: true): Alert status
- `last_triggered_at` (datetime): Last trigger timestamp
- `last_price` (decimal): Last known price

**notification_channels**
- `channel_type` (string, not null): Provider type (browser, log, email, telegram)
- `name` (string, not null): Display name
- `config` (jsonb, default: {}): Provider-specific configuration
- `enabled` (boolean, default: true): Channel status

**alert_triggers**
- `alert_id` (references alerts): Associated alert
- `triggered_at` (datetime, not null): Trigger timestamp
- `price` (decimal, not null): Price at trigger time
- `notification_status` (string, default: pending): Status (pending, sent, failed)

## Extending the Notification System

Adding a new notification provider requires three steps:

### 1. Create Provider Class

```ruby
# app/services/notifications/email_provider.rb
module Notifications
  class EmailProvider < BaseProvider
    def send_notification(alert, trigger)
      return false unless available?

      notification_data = format_message(alert, trigger)
      
      # Send email using your preferred method
      AlertMailer.alert_triggered(
        channel.config['recipient'],
        notification_data
      ).deliver_later

      log_info "Email sent for #{alert.symbol}"
      true
    rescue => e
      log_error "Failed to send email", e
      false
    end
  end
end
```

### 2. Update Model

```ruby
# app/models/notification_channel.rb
CHANNEL_TYPES = %w[browser log email telegram].freeze

def provider
  case channel_type
  when 'email'
    Notifications::EmailProvider.new(self)
  # ... other cases
  end
end
```

### 3. Add Validation

```ruby
# app/models/notification_channel.rb
def validate_channel_config
  case channel_type
  when 'email'
    if config['recipient'].blank?
      errors.add(:config, "must include 'recipient' for email channels")
    end
  end
end
```

## Configuration

### Environment Variables

```bash
REDIS_URL=redis://localhost:6379/0  # Redis connection URL
RAILS_ENV=development                # Rails environment
```

### Binance WebSocket

- URL: `wss://stream.binance.com:9443/ws`
- No API key required for public ticker data
- Documentation: https://binance-docs.github.io/apidocs/spot/en/#websocket-market-streams

### Adding Symbols

Edit `config/symbols.yml`:

```yaml
available_symbols:
  - BTCUSDT
  - ETHUSDT
  - BNBUSDT
  # Add your symbols here
```

## Development

### Running Tests

```bash
# Run all specs
rspec

# Run with documentation format
rspec --format documentation

# Run specific file
rspec spec/models/alert_spec.rb

# Run specific test
rspec spec/models/alert_spec.rb:10
```

### Test Coverage

Test coverage is automatically tracked using SimpleCov. After running tests:

```bash
rspec
```

View the coverage report:

```bash
open coverage/index.html
```

Current coverage groups:
- Models
- Controllers
- Jobs
- Services
- Channels
- Libraries

### Code Quality

```bash
bundle exec rubocop
```

### Console Access

```bash
rails console
```

### Viewing Logs

```bash
tail -f log/development.log  # Rails application logs
tail -f log/alerts.log       # Alert trigger logs
tail -f log/sidekiq.log      # Sidekiq worker logs
```

## Project Structure

```
app/
├── channels/
│   ├── application_cable/
│   ├── alert_notification_channel.rb
│   └── price_channel.rb
├── controllers/api/
│   ├── alerts_controller.rb
│   ├── notification_channels_controller.rb
│   └── prices_controller.rb
├── javascript/
│   ├── components/
│   │   ├── App.jsx
│   │   ├── Dashboard.jsx
│   │   ├── AlertManager.jsx
│   │   └── NotificationSettings.jsx
│   ├── hooks/
│   │   ├── usePriceStream.js
│   │   └── useNotifications.js
│   └── utils/
│       └── cable.js
├── jobs/
│   ├── alert_checker_job.rb
│   └── websocket_health_check_job.rb
├── models/
│   ├── alert.rb
│   ├── notification_channel.rb
│   └── alert_trigger.rb
└── services/
    ├── notifications/
    │   ├── base_provider.rb
    │   ├── browser_provider.rb
    │   └── log_provider.rb
    ├── notification_dispatcher.rb
    └── price_update_subscriber.rb

lib/
└── binance_websocket_client.rb

config/
├── cable.yml
├── sidekiq.yml
└── routes.rb
```

## Troubleshooting

### WebSocket Connection Issues

Check if the WebSocket process is running:
```bash
ps aux | grep binance_websocket_client
```

Check WebSocket health via Redis:
```bash
# Check last heartbeat (should be recent timestamp)
redis-cli get websocket:heartbeat

# Check process ID
redis-cli get websocket:pid
```

Check logs for connection errors:
```bash
grep "WebSocket" log/development.log
```

The WebSocket client automatically:
- Reconnects on connection loss (5s delay)
- Publishes heartbeat every 30s
- Gets killed and restarted by Foreman if heartbeat stops

### No Price Updates

Ensure at least one alert exists. The system only subscribes to symbols with active alerts.

### Notifications Not Appearing

1. Verify browser notification permission is granted
2. Check that at least one notification channel is enabled
3. Confirm Redis is running: `redis-cli ping`
4. Check Action Cable connection in browser developer console

### Alerts Not Triggering

1. Verify alert has not already been triggered (check if status shows "Triggered & Disabled")
2. Check that price actually crosses the threshold
3. Confirm direction is correct (up: from below to above, down: from above to below)
4. Review `alert_triggers` table for trigger history

Note: Once an alert triggers, it automatically disables and will not trigger again. Create a new alert if needed.

## Deployment

### Build Assets

```bash
bun run build
bun run build:css
```

### Database Migration

```bash
RAILS_ENV=production rails db:migrate
RAILS_ENV=production rails db:seed
```

### Process Management

Use a process manager like systemd, Docker, or Kamal to run:
- Rails server
- Sidekiq worker
- WebSocket client
- Redis server

Example with Docker Compose:

```yaml
services:
  web:
    command: bundle exec rails server -p 3000
  sidekiq:
    command: bundle exec sidekiq -C config/sidekiq.yml
  websocket:
    command: bundle exec ruby lib/binance_websocket_client.rb
  redis:
    image: redis:7
```

## Security Considerations

- CSRF protection enabled for all state-changing requests
- SQL injection prevention via ActiveRecord parameterization
- XSS prevention via React automatic escaping
- Content Security Policy configured
- Database credentials stored in encrypted credentials file

## License

MIT

## Contributing

Contributions are welcome. Please submit pull requests with:
- Clear description of changes
- Updated tests if applicable
- Updated documentation if applicable
