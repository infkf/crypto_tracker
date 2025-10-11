class WebsocketHealthCheckJob < ApplicationJob
  queue_as :websocket

  # Run every 30 seconds to check if WebSocket process is alive
  def perform
    redis = Redis.new(url: ENV.fetch("REDIS_URL", "redis://localhost:6379/0"))

    # Check last heartbeat from WebSocket client
    last_heartbeat = redis.get("websocket:heartbeat")
    last_heartbeat_time = last_heartbeat ? Time.at(last_heartbeat.to_i) : nil
    pid = redis.get("websocket:pid")

    # If no heartbeat in last 90 seconds, WebSocket worker is likely down
    if last_heartbeat_time.nil? || (Time.now - last_heartbeat_time) > 90
      Rails.logger.error "WebSocket worker is down! Last heartbeat: #{last_heartbeat_time || 'never'}"

      # Publish unhealthy status
      redis.publish("websocket:health", {
        status: "unhealthy",
        timestamp: Time.now.to_i,
        last_heartbeat: last_heartbeat_time&.to_i,
        pid: pid
      }.to_json)

      BinancePriceStreamWorker.ensure_running
    else
      Rails.logger.debug "WebSocket is healthy (heartbeat #{(Time.now - last_heartbeat_time).to_i}s ago)"
      redis.publish("websocket:health", {
        status: "healthy",
        timestamp: Time.now.to_i,
        last_heartbeat: last_heartbeat_time.to_i,
        pid: pid
      }.to_json)
    end

    # Update our own check timestamp
    redis.set("websocket:last_health_check", Time.now.to_i)

    # Schedule next check in 30 seconds
    WebsocketHealthCheckJob.set(wait: 30.seconds).perform_later
  rescue => e
    Rails.logger.error "WebSocket health check failed: #{e.message}"
    Rails.logger.error e.backtrace.join("\n")

    # Retry in 30 seconds anyway
    WebsocketHealthCheckJob.set(wait: 30.seconds).perform_later
  end

end
