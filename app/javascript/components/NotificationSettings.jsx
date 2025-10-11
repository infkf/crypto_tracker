import React, { useState, useEffect, useCallback } from 'react';
import { api } from '../utils/api';
import './NotificationSettings.css';

function NotificationSettings({ permission, onRequestPermission }) {
  const [channels, setChannels] = useState([]);
  const [loading, setLoading] = useState(true);
  const [telegramStatus, setTelegramStatus] = useState(null);
  const [telegramLoading, setTelegramLoading] = useState(true);
  const [telegramError, setTelegramError] = useState('');
  const [authInProgress, setAuthInProgress] = useState(false);

  useEffect(() => {
    loadChannels();
    loadTelegramStatus();
    injectTelegramScript();
  }, []);

  const loadChannels = useCallback(async () => {
    try {
      const response = await api.get('/api/notification_channels');
      const data = await response.json();
      setChannels(data.channels);
    } catch (error) {
      console.error('Error loading channels:', error);
    } finally {
      setLoading(false);
    }
  }, []);

  const loadTelegramStatus = useCallback(async () => {
    try {
      setTelegramLoading(true);
      const response = await api.get('/api/telegram');
      const data = await response.json();
      setTelegramStatus(data);
      setTelegramError(data.error || '');
    } catch (error) {
      console.error('Error loading Telegram status:', error);
      setTelegramError('Unable to load Telegram status. Check TELEGRAM_BOT_TOKEN configuration.');
    } finally {
      setTelegramLoading(false);
    }
  }, []);

  const injectTelegramScript = () => {
    if (window.Telegram && window.Telegram.Login) {
      return;
    }

    if (document.querySelector('script[data-telegram-widget]')) {
      return;
    }

    const script = document.createElement('script');
    script.src = 'https://telegram.org/js/telegram-widget.js?22';
    script.async = true;
    script.setAttribute('data-telegram-widget', 'true');
    document.body.appendChild(script);
  };

  const handleToggle = async (channel) => {
    try {
      if (channel.channel_type === 'telegram' && !(telegramStatus && telegramStatus.connected)) {
        setTelegramError('Connect Telegram before enabling this channel.');
        return;
      }

      await api.post(`/api/notification_channels/${channel.id}/toggle`, {});
      await loadChannels();
    } catch (error) {
      console.error('Error toggling channel:', error);
    }
  };

  const handleTelegramConnect = () => {
    if (!telegramStatus || !telegramStatus.bot_id) {
      setTelegramError('Telegram bot information is unavailable.');
      return;
    }

    if (!(window.Telegram && window.Telegram.Login && window.Telegram.Login.auth)) {
      setTelegramError('Telegram login script not loaded yet. Please try again in a moment.');
      return;
    }

    setTelegramError('');
    setAuthInProgress(true);

    window.Telegram.Login.auth({
      bot_id: telegramStatus.bot_id,
      request_access: 'write'
    }, async (data) => {
      try {
        const response = await api.post('/api/telegram', { telegram: data });
        const payload = await response.json();
        setTelegramStatus(payload);
        setTelegramError(payload.error || '');
        await loadChannels();
      } catch (error) {
        console.error('Error connecting Telegram:', error);
        setTelegramError('Failed to connect Telegram. Please try again.');
      } finally {
        setAuthInProgress(false);
      }
    });
  };

  const handleTelegramDisconnect = async () => {
    try {
      setTelegramError('');
      const response = await api.delete('/api/telegram');
      const payload = await response.json();
      setTelegramStatus(payload);
      await loadChannels();
    } catch (error) {
      console.error('Error disconnecting Telegram:', error);
      setTelegramError('Failed to disconnect Telegram.');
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
      telegram: 'Send alert messages through your Telegram bot'
    };
    return descriptions[type] || 'Unknown notification type';
  };

  const renderTelegramConfig = () => {
    if (telegramLoading) {
      return <div className="channel-config warning">Checking Telegram connection…</div>;
    }

    if (telegramError) {
      return <div className="channel-config error">{telegramError}</div>;
    }

    if (!telegramStatus || !telegramStatus.connected) {
      return (
        <div className="telegram-actions">
          <p>Connect your Telegram account to receive alerts via bot messages.</p>
          <button
            className="btn btn-telegram"
            onClick={handleTelegramConnect}
            disabled={authInProgress}
          >
            {authInProgress ? 'Connecting…' : 'Connect Telegram'}
          </button>
        </div>
      );
    }

    return (
      <div className="telegram-actions connected">
        <div className="telegram-details">
          <p>Connected as <strong>@{telegramStatus.username || 'user'}</strong></p>
          <p>Chat ID: <code>{telegramStatus.chat_id}</code></p>
          {telegramStatus.connected_at && (
            <p className="connected-at">Connected on {new Date(telegramStatus.connected_at).toLocaleString()}</p>
          )}
        </div>
        <div className="telegram-buttons">
          <button className="btn btn-secondary" onClick={handleTelegramDisconnect}>
            Disconnect
          </button>
        </div>
      </div>
    );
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
                  {channel.channel_type === 'telegram' && renderTelegramConfig()}
                </div>
              </div>

              <div className="channel-actions">
                <label className="toggle-switch">
                  <input
                    type="checkbox"
                    checked={channel.enabled}
                    onChange={() => handleToggle(channel)}
                    disabled={channel.channel_type === 'telegram' && !(telegramStatus && telegramStatus.connected)}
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
