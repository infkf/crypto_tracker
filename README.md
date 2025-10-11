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
- `PriceUpdateSubscriber`: Subscribes to Redis pub/sub, broadcasts to Action Cable (managed by Sidekiq lifecycle)
- `AlertChecker`: Checks alerts against price updates, triggers notifications
- `NotificationDispatcher`: Routes notifications to enabled channels
- `PriceFetcher`: Handles price fetching from cache/Binance API with timeout and error handling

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
  → PriceUpdateSubscriber (runs in Sidekiq process)
    ├→ Action Cable → Browser (real-time price updates)
    └→ AlertChecker
       → NotificationDispatcher
       → Notification Providers (Browser, Log, etc.)
       → Action Cable → Browser (alert notifications)
```

### Process Architecture

The application runs multiple processes in development (via `bin/dev`):

1. **Rails Web Server** (Puma): Serves HTTP requests and Action Cable connections
2. **Sidekiq Worker**: Runs background jobs and manages the price subscriber
3. **WebSocket Client**: Standalone process that connects to Binance and publishes to Redis

**Key Improvements:**

- **PriceUpdateSubscriber** now runs inside the Sidekiq process instead of a bare thread in the web process
- Uses Sidekiq's lifecycle hooks (`on(:startup)`, `on(:quiet)`, `on(:shutdown)`) for proper management
- Supports graceful shutdown with proper cleanup of Redis connections
- Automatically reconnects to Redis if the connection is lost
- If the subscriber crashes, Sidekiq will restart it (unlike the previous unsupervised thread)
- The web process no longer performs blocking Redis I/O, improving stability

### Performance Optimizations

**In-Memory Price Tracking:**

The system tracks `last_price` for each alert in Redis (in-memory) rather than writing to PostgreSQL on every price tick. This provides significant performance benefits:

- **Before**: Every price update resulted in a database write (`UPDATE alerts SET last_price = ...`)
  - With 100 alerts and 1 tick/second, this meant 100 writes/second to the database
  - Database became a bottleneck as alert count grew
  
- **After**: Price tracking happens in Redis with keys like `alert:{id}:last_price`
  - Database writes only occur when an alert **actually triggers** (rare event)
  - Redis handles high-frequency reads/writes with minimal overhead
  - Keys auto-expire after 24 hours as a safety measure
  - Redis keys are automatically cleaned up when alerts are deleted

**Example**: With 1000 alerts monitoring 50 symbols at 1 tick/second each, the old approach would generate **50,000 database writes per second**. The new approach generates **zero** database writes during normal operation, only writing when alerts trigger.

**WebSocket Reload Optimization:**

The system notifies the WebSocket client to reload monitored symbols only when relevant changes occur:

- **Before**: Every database commit triggered a reload notification, including internal status updates
  - Result: Continuous reload messages flooding Redis and forcing unnecessary database queries
  
- **After**: Reload notifications only fire when:
  - New alerts are created (symbol added)
  - Alerts are destroyed (symbol removed)
  - Alert symbols change (rare)
  - Alert enabled/disabled status changes (affects monitoring)

- **Skipped**: No notifications for:
  - Price updates (now in Redis, no DB commit)
  - Trigger timestamp updates (internal bookkeeping)
  - Threshold changes (doesn't affect monitored symbols)

This prevents runaway Redis notifications and reduces unnecessary database queries from the WebSocket client.

**API Resilience & SOLID Principles:**

Price fetching logic has been extracted from the controller into a dedicated `PriceFetcher` service, following Single Responsibility Principle:

- **Before**: Controller directly called Binance API with `Net::HTTP.get(uri)` (no timeout, blocks indefinitely)
  - Could tie up all Puma threads during Binance outages
  - No error classification or rate limit handling
  - Business logic mixed with HTTP concerns in controller
  
- **After**: `PriceFetcher` service handles all fetching logic:
  - **2-second timeout** on HTTP requests (prevents thread starvation)
  - **Error classification**: Distinguishes timeouts, rate limits, 4xx, 5xx errors
  - **Stale cache fallback**: Returns 1-hour-old data when Binance is unavailable
  - **Dual caching strategy**:
    - Fresh cache (60s TTL) for normal operation
    - Stale cache (1h TTL) for resilience during outages
  - **Clean separation**: Controller only orchestrates, service handles business logic

**Example resilience**: If Binance rate-limits or times out, the system automatically falls back to stale cached data rather than failing the request. The frontend receives the price with a `stale: true` flag.

### Alert Trigger Logic

Alerts trigger when price **crosses** the threshold in the specified direction:

- **Up direction**: Alert fires when `last_price < threshold AND current_price >= threshold`
- **Down direction**: Alert fires when `last_price > threshold AND current_price <= threshold`

**Baseline Price Requirement:**

To detect a true "crossing," the system requires a baseline price before an alert can trigger:

1. When an alert is first created, it has no baseline price
2. The **first price update** establishes the baseline (stored in Redis)
3. **Subsequent price updates** can then detect crossings

**Example**: If you create a "down" alert at $45,000 when BTC is already at $44,000, the alert will **not** trigger immediately. It will only trigger if the price rises back above $45,000 and then crosses back down through it.

This prevents false triggers and ensures alerts only fire on actual price movements that cross the threshold, not on alerts created when the price is already past the threshold.

**One-shot alerts:** After an alert triggers, it is automatically disabled and will not fire again. The alert remains visible in the UI with its trigger history. Users cannot re-enable triggered alerts but can create new alerts with the same or different thresholds.

## Database Schema

**alerts**
- `symbol` (string, not null): Cryptocurrency symbol (e.g., BTCUSDT)
- `threshold_price` (decimal, not null): Price threshold
- `direction` (string, not null): "up" or "down"
- `enabled` (boolean, default: true): Alert status
- `last_triggered_at` (datetime): Last trigger timestamp
- `last_price` (decimal): Price at trigger time (only written when alert fires; interim prices tracked in Redis)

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
