import React, { useState, useEffect } from 'react';
import { api } from '../utils/api';
import './NotificationSettings.css';

function NotificationSettings({ permission, onRequestPermission }) {
  const [channels, setChannels] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    loadChannels();
  }, []);

  const loadChannels = async () => {
    try {
      const response = await api.get('/api/notification_channels');
      const data = await response.json();
      setChannels(data.channels);
      setLoading(false);
    } catch (error) {
      console.error('Error loading channels:', error);
      setLoading(false);
    }
  };

  const handleToggle = async (id) => {
    try {
      await api.post(`/api/notification_channels/${id}/toggle`, {});
      loadChannels();
    } catch (error) {
      console.error('Error toggling channel:', error);
    }
  };

  if (loading) {
    return (
      <div className="loading">
        <div className="spinner"></div>
        <p>Loading settings...</p>
      </div>
    );
  }

  const getChannelIcon = (type) => {
    const icons = {
      browser: '🔔',
      log: '📝',
      email: '📧',
      telegram: '💬'
    };
    return icons[type] || '📬';
  };

  const getChannelDescription = (type) => {
    const descriptions = {
      browser: 'Receive real-time notifications in your browser',
      log: 'Write alert triggers to a log file',
      email: 'Send email notifications (coming soon)',
      telegram: 'Send messages via Telegram bot (coming soon)'
    };
    return descriptions[type] || 'Unknown notification type';
  };

  return (
    <div className="notification-settings">
      <div className="settings-header">
        <h2>Notification Settings</h2>
        <p>Configure how you want to receive alert notifications</p>
      </div>

      {permission !== 'granted' && (
        <div className="permission-banner">
          <div className="banner-content">
            <div className="banner-icon">⚠️</div>
            <div className="banner-text">
              <h3>Browser Notifications Disabled</h3>
              <p>Enable browser notifications to receive real-time alerts when prices cross your thresholds.</p>
            </div>
          </div>
          <button className="btn btn-primary" onClick={onRequestPermission}>
            Enable Notifications
          </button>
        </div>
      )}

      {permission === 'granted' && (
        <div className="permission-banner success">
          <div className="banner-content">
            <div className="banner-icon">✓</div>
            <div className="banner-text">
              <h3>Browser Notifications Enabled</h3>
              <p>You'll receive real-time notifications when your alerts are triggered.</p>
            </div>
          </div>
        </div>
      )}

      <div className="channels-section">
        <h3>Notification Channels</h3>
        <p className="section-subtitle">
          Alerts will be sent to all enabled channels. You can enable multiple channels to receive notifications in different ways.
        </p>

        <div className="channels-list">
          {channels.map(channel => (
            <div key={channel.id} className={`channel-card ${!channel.enabled ? 'disabled' : ''}`}>
              <div className="channel-header">
                <div className="channel-icon">{getChannelIcon(channel.channel_type)}</div>
                <div className="channel-info">
                  <h4>{channel.name}</h4>
                  <p>{getChannelDescription(channel.channel_type)}</p>
                  {channel.channel_type === 'log' && channel.config.log_path && (
                    <div className="channel-config">
                      📁 Log file: <code>{channel.config.log_path}</code>
                    </div>
                  )}
                </div>
              </div>

              <div className="channel-actions">
                <label className="toggle-switch">
                  <input
                    type="checkbox"
                    checked={channel.enabled}
                    onChange={() => handleToggle(channel.id)}
                  />
                  <span className="toggle-slider"></span>
                </label>
              </div>
            </div>
          ))}
        </div>
      </div>

      <div className="info-section">
        <h3>How It Works</h3>
        <div className="info-grid">
          <div className="info-card">
            <div className="info-icon">1️⃣</div>
            <h4>Create Alerts</h4>
            <p>Set price thresholds for your favorite cryptocurrencies</p>
          </div>
          <div className="info-card">
            <div className="info-icon">2️⃣</div>
            <h4>Real-Time Monitoring</h4>
            <p>Our system watches prices 24/7 via Binance WebSocket</p>
          </div>
          <div className="info-card">
            <div className="info-icon">3️⃣</div>
            <h4>Get Notified</h4>
            <p>Receive instant notifications when prices cross your thresholds</p>
          </div>
        </div>
      </div>

      <div className="extensibility-section">
        <h3>💡 Extensible Architecture</h3>
        <p>
          The notification system is designed to be easily extensible. Each notification channel is a separate provider
          that implements a simple interface. Adding new notification methods (email, Telegram, SMS, webhooks, etc.)
          is straightforward - just create a new provider class and register it!
        </p>
        <div className="code-snippet">
          <code>
            {`// Add new providers in app/services/notifications/
class EmailProvider < BaseProvider
  def send_notification(alert, trigger)
    # Your email sending logic here
  end
end`}
          </code>
        </div>
      </div>
    </div>
  );
}

export default NotificationSettings;

