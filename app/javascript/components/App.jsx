import React, { useState } from 'react';
import Dashboard from './Dashboard';
import AlertManager from './AlertManager';
import NotificationSettings from './NotificationSettings';
import { useNotifications } from '../hooks/useNotifications';
import './App.css';

function App() {
  const [activeTab, setActiveTab] = useState('dashboard');
  const { notifications, permission, requestPermission, clearNotifications, removeNotification } = useNotifications();

  // Auto-request notification permission on mount if not granted
  React.useEffect(() => {
    if (permission === 'default') {
      requestPermission();
    }
  }, []);

  return (
    <div className="app">
      <header className="app-header">
        <div className="header-content">
          <div className="header-title">
            <h1>🚨 Crypto Alert Service</h1>
            <p>Real-time cryptocurrency price alerts</p>
          </div>
          
          {notifications.length > 0 && (
            <div className="notification-badge">
              {notifications.length} new alert{notifications.length !== 1 ? 's' : ''}
            </div>
          )}
        </div>
        
        <nav className="nav-tabs">
          <button 
            className={activeTab === 'dashboard' ? 'active' : ''} 
            onClick={() => setActiveTab('dashboard')}
          >
            📊 Dashboard
          </button>
          <button 
            className={activeTab === 'alerts' ? 'active' : ''} 
            onClick={() => setActiveTab('alerts')}
          >
            🔔 Alerts
          </button>
          <button 
            className={activeTab === 'settings' ? 'active' : ''} 
            onClick={() => setActiveTab('settings')}
          >
            ⚙️ Settings
          </button>
        </nav>
      </header>
      
      <main className="app-main">
        {activeTab === 'dashboard' && (
          <Dashboard 
            notifications={notifications} 
            onClearNotifications={clearNotifications}
            onRemoveNotification={removeNotification}
          />
        )}
        {activeTab === 'alerts' && <AlertManager />}
        {activeTab === 'settings' && (
          <NotificationSettings 
            permission={permission}
            onRequestPermission={requestPermission}
          />
        )}
      </main>
      
      <footer className="app-footer">
        <p>Powered by Rails + React + Bun + Binance WebSocket API</p>
      </footer>
    </div>
  );
}

export default App;

