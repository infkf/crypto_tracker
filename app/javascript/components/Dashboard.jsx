import React, { useState, useEffect } from 'react';
import { usePriceStream } from '../hooks/usePriceStream';
import { api } from '../utils/api';
import './Dashboard.css';

function Dashboard({ notifications, onClearNotifications, onRemoveNotification }) {
  const { prices, connected } = usePriceStream();
  const [alerts, setAlerts] = useState([]);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    // Fetch alerts to show statistics
    api.get('/api/alerts')
      .then(res => res.json())
      .then(data => {
        setAlerts(data.alerts);
        setLoading(false);
      })
      .catch(error => {
        console.error('Error fetching alerts:', error);
        setLoading(false);
      });
  }, []);

  const activeAlerts = alerts.filter(a => a.enabled);
  const priceList = Object.entries(prices);

  return (
    <div className="dashboard">
      <div className="stats-grid">
        <div className="stat-card">
          <div className="stat-icon">🔔</div>
          <div className="stat-content">
            <div className="stat-value">{activeAlerts.length}</div>
            <div className="stat-label">Active Alerts</div>
          </div>
        </div>

        <div className="stat-card">
          <div className="stat-icon">📊</div>
          <div className="stat-content">
            <div className="stat-value">{priceList.length}</div>
            <div className="stat-label">Monitored Symbols</div>
          </div>
        </div>

        <div className="stat-card">
          <div className="stat-icon">⚡</div>
          <div className="stat-content">
            <div className="stat-value">{notifications.length}</div>
            <div className="stat-label">Recent Triggers</div>
          </div>
        </div>

        <div className="stat-card">
          <div className={`stat-icon ${connected ? 'connected' : 'disconnected'}`}>
            {connected ? '✓' : '✗'}
          </div>
          <div className="stat-content">
            <div className="stat-value">{connected ? 'Connected' : 'Disconnected'}</div>
            <div className="stat-label">WebSocket Status</div>
          </div>
        </div>
      </div>

      <div className="dashboard-grid">
        <div className="dashboard-section prices-section">
          <h2>Real-Time Prices</h2>
          {priceList.length === 0 ? (
            <div className="empty-state">
              <p>No prices yet. Create an alert to start monitoring prices.</p>
            </div>
          ) : (
            <div className="price-list">
              {priceList.map(([symbol, data]) => (
                <div key={symbol} className="price-item">
                  <div className="price-symbol">{symbol}</div>
                  <div className="price-value">${data.price?.toLocaleString()}</div>
                  {data.data?.price_change_percent && (
                    <div className={`price-change ${data.data.price_change_percent >= 0 ? 'positive' : 'negative'}`}>
                      {data.data.price_change_percent >= 0 ? '↑' : '↓'} {Math.abs(data.data.price_change_percent).toFixed(2)}%
                    </div>
                  )}
                </div>
              ))}
            </div>
          )}
        </div>

        <div className="dashboard-section notifications-section">
          <div className="section-header">
            <h2>Recent Notifications</h2>
            {notifications.length > 0 && (
              <button className="clear-btn" onClick={onClearNotifications}>
                Clear All
              </button>
            )}
          </div>

          {notifications.length === 0 ? (
            <div className="empty-state">
              <p>No notifications yet. Alerts will appear here when triggered.</p>
            </div>
          ) : (
            <div className="notification-list">
              {notifications.map((notification, index) => (
                <div key={index} className="notification-item">
                  <div className="notification-header">
                    <span className="notification-symbol">{notification.symbol}</span>
                    <button 
                      className="notification-close"
                      onClick={() => onRemoveNotification(notification.alert_id)}
                    >
                      ×
                    </button>
                  </div>
                  <div className="notification-message">{notification.message}</div>
                  <div className="notification-time">
                    {new Date(notification.triggered_at).toLocaleString()}
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

export default Dashboard;

