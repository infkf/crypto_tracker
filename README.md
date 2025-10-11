# Crypto Alert Service

Real-time cryptocurrency price alerts via Binance WebSocket API.

## Stack

- **Backend**: Rails 8.0, Sidekiq, Redis, PostgreSQL, EventMachine
- **Frontend**: React 18, Action Cable, Bun
- **External**: Binance WebSocket API

## Setup

```bash
bundle install && bun install
rails db:create db:migrate db:seed
bin/dev
```

Visit http://localhost:3000

## Architecture

### Process Model
- **Puma**: Rails web server
- **Sidekiq**: Background jobs + price subscriber
- **EventMachine**: Binance WebSocket client
- **Bun** (dev only): Asset watchers (JS/CSS)

### Data Flow
```
Binance WebSocket → Redis Pub/Sub → PriceUpdateSubscriber
                                    ├→ Cache prices (Redis)
                                    ├→ Broadcast (Action Cable)
                                    └→ Check alerts → Notify
```

### Components

**Models**
- `Alert`: Threshold-based price alerts
- `NotificationChannel`: Delivery configuration
- `AlertTrigger`: Trigger history

**Services**
- `PriceUpdateSubscriber`: Redis subscriber (runs in Sidekiq)
- `PriceFetcher`: API fallback with timeout/stale cache
- `AlertChecker`: Crossing detection with 5s cooldown
- `NotificationDispatcher`: Multi-channel delivery
- `Notifications::BrowserProvider`: Action Cable notifications
- `Notifications::LogProvider`: File logging

**Jobs**
- `WebsocketHealthCheckJob`: Monitor/restart WS client (every 30s)

## API

### Alerts
- `POST /api/alerts` - Create (`symbol`, `threshold_price`, `direction`, `enabled`)
- `GET /api/alerts` - List
- `PATCH /api/alerts/:id` - Update
- `DELETE /api/alerts/:id` - Delete

### Channels
- `GET /api/notification_channels` - List
- `POST /api/notification_channels/:id/toggle` - Enable/disable

### Prices
- `GET /api/prices` - Current prices for monitored symbols
- `GET /api/prices/:symbol` - Specific symbol

### Symbols
- `GET /api/symbols` - Available symbols

## Alert Behavior

**Crossing Detection**: Requires baseline price. Alert fires when price crosses threshold in specified direction.

**Repeatable**: Alerts remain enabled after triggering. 5-second cooldown prevents duplicates.

**Example**:
```
Create: BTC > $50k (up alert)
Price: $49k → baseline set, no trigger
Price: $51k → crosses up through $50k → trigger
Price: $49k → crosses down through $50k → no trigger (wrong direction)
Price: $51k → crosses up again → trigger (after cooldown)
```

## Database Schema

**alerts**
- `symbol`, `threshold_price`, `direction` (up/down)
- `enabled`, `last_triggered_at`, `last_price`

**notification_channels**
- `channel_type` (browser, log), `name`, `config` (jsonb), `enabled`

**alert_triggers**
- `alert_id`, `triggered_at`, `price`, `notification_status`

## Configuration

- `config/symbols.yml` - Available trading pairs
- Redis: `ENV['REDIS_URL']` (default: localhost:6379)
- Database: `config/database.yml`
- Telegram Bot: set `TELEGRAM_BOT_TOKEN` in `.env` (BotFather token)

## Development

```bash
bin/dev           # Start all processes
rails c           # Console
rails db:reset    # Reset database
bundle exec rspec # Run tests
```

## Production Deployment

1. Pre-compile assets: `bun build`
2. Run migrations: `rails db:migrate`
3. Start processes:
   - `bundle exec puma -C config/puma.rb`
   - `bundle exec sidekiq -C config/sidekiq.yml`
   - `bundle exec ruby lib/binance_websocket_client.rb`

## Testing

- **Coverage**: 67.75%
- **Tests**: 222 examples
- Run: `bundle exec rspec`

## Monitoring

- Sidekiq Web UI: `/sidekiq` (when configured)
- Redis keys:
  - `price:{SYMBOL}` - Cached prices (60s TTL)
  - `stale_price:{SYMBOL}` - Fallback cache (1h TTL)
  - `alert:{id}:last_price` - Price tracking (24h TTL)
  - `websocket:heartbeat` - Health check (120s TTL)

## Extending Notifications

1. Create provider: `app/services/notifications/my_provider.rb`
   ```ruby
   class Notifications::MyProvider < Notifications::BaseProvider
     def send_notification(alert, trigger)
       # Implementation
     end
   end
   ```

2. Add to NotificationChannel model:
   ```ruby
   CHANNEL_TYPES = %w[browser log my_provider]
   ```

3. Seed: `NotificationChannel.create!(channel_type: 'my_provider', name: 'My Service')`

## Telegram Notifications

1. Create a bot via [@BotFather](https://t.me/BotFather) and copy the token.
2. Set `TELEGRAM_BOT_TOKEN` in your environment or `.env` file before starting the app.
3. Visit the **Notification Settings** tab and use **Connect Telegram** to authorize the bot.
4. After authorization a chat ID is stored and the Telegram channel is enabled automatically.
