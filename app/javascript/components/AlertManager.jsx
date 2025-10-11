import React, { useState, useEffect } from 'react';
import { api } from '../utils/api';
import './AlertManager.css';

function AlertManager() {
  const [alerts, setAlerts] = useState([]);
  const [symbols, setSymbols] = useState([]);
  const [loading, setLoading] = useState(true);
  const [showForm, setShowForm] = useState(false);
  const [formData, setFormData] = useState({
    symbol: '',
    threshold_price: '',
    direction: 'up'
  });
  const [editingId, setEditingId] = useState(null);
  const [error, setError] = useState('');

  useEffect(() => {
    loadAlerts();
    loadSymbols();
  }, []);

  const loadAlerts = async () => {
    try {
      const response = await api.get('/api/alerts');
      const data = await response.json();
      setAlerts(data.alerts);
      setLoading(false);
    } catch (error) {
      console.error('Error loading alerts:', error);
      setLoading(false);
    }
  };

  const loadSymbols = async () => {
    try {
      const response = await api.get('/api/symbols');
      const data = await response.json();
      setSymbols(data.symbols);
    } catch (error) {
      console.error('Error loading symbols:', error);
    }
  };

  const handleSubmit = async (e) => {
    e.preventDefault();
    setError('');

    try {
      const response = editingId 
        ? await api.patch(`/api/alerts/${editingId}`, { alert: formData })
        : await api.post('/api/alerts', { alert: formData });

      const data = await response.json();

      if (response.ok) {
        loadAlerts();
        resetForm();
      } else {
        setError(data.errors.join(', '));
      }
    } catch (error) {
      console.error('Error saving alert:', error);
      setError('Failed to save alert');
    }
  };

  const handleDelete = async (id) => {
    if (!confirm('Are you sure you want to delete this alert?')) return;

    try {
      await api.delete(`/api/alerts/${id}`);
      loadAlerts();
    } catch (error) {
      console.error('Error deleting alert:', error);
    }
  };


  const startEdit = (alert) => {
    setEditingId(alert.id);
    setFormData({
      symbol: alert.symbol,
      threshold_price: alert.threshold_price,
      direction: alert.direction
    });
    setShowForm(true);
    setError('');
  };

  const resetForm = () => {
    setFormData({
      symbol: '',
      threshold_price: '',
      direction: 'up'
    });
    setEditingId(null);
    setShowForm(false);
    setError('');
  };

  if (loading) {
    return (
      <div className="loading">
        <div className="spinner"></div>
        <p>Loading alerts...</p>
      </div>
    );
  }

  return (
    <div className="alert-manager">
      <div className="manager-header">
        <h2>Alert Management</h2>
        <button 
          className="btn btn-primary"
          onClick={() => setShowForm(!showForm)}
        >
          {showForm ? '✕ Cancel' : '+ New Alert'}
        </button>
      </div>

      {showForm && (
        <form className="alert-form" onSubmit={handleSubmit}>
          <h3>{editingId ? 'Edit Alert' : 'Create New Alert'}</h3>
          
          {error && <div className="form-error">{error}</div>}

          <div className="form-grid">
            <div className="form-group">
              <label>Symbol</label>
              <select
                value={formData.symbol}
                onChange={(e) => setFormData({ ...formData, symbol: e.target.value })}
                required
              >
                <option value="">Select a symbol...</option>
                {symbols.map(symbol => (
                  <option key={symbol} value={symbol}>{symbol}</option>
                ))}
              </select>
            </div>

            <div className="form-group">
              <label>Threshold Price ($)</label>
              <input
                type="number"
                step="0.00000001"
                value={formData.threshold_price}
                onChange={(e) => setFormData({ ...formData, threshold_price: e.target.value })}
                placeholder="e.g., 45000"
                required
              />
            </div>

            <div className="form-group">
              <label>Direction</label>
              <div className="radio-group">
                <label className="radio-label">
                  <input
                    type="radio"
                    value="up"
                    checked={formData.direction === 'up'}
                    onChange={(e) => setFormData({ ...formData, direction: e.target.value })}
                  />
                  <span>📈 Up (crosses above threshold)</span>
                </label>
                <label className="radio-label">
                  <input
                    type="radio"
                    value="down"
                    checked={formData.direction === 'down'}
                    onChange={(e) => setFormData({ ...formData, direction: e.target.value })}
                  />
                  <span>📉 Down (crosses below threshold)</span>
                </label>
              </div>
            </div>

          </div>

          <div className="form-actions">
            <button type="submit" className="btn btn-primary">
              {editingId ? 'Update Alert' : 'Create Alert'}
            </button>
            <button type="button" className="btn btn-secondary" onClick={resetForm}>
              Cancel
            </button>
          </div>
        </form>
      )}

      <div className="alerts-list">
        {alerts.length === 0 ? (
          <div className="empty-state">
            <p>No alerts yet. Create your first alert to get started!</p>
          </div>
        ) : (
          alerts.map(alert => (
            <div key={alert.id} className={`alert-card ${!alert.enabled ? 'disabled' : ''}`}>
              <div className="alert-main">
                <div className="alert-symbol-badge">{alert.symbol}</div>
                <div className="alert-details">
                  <div className="alert-condition">
                    {alert.direction === 'up' ? '📈' : '📉'} 
                    {' '}Price crosses {alert.direction} through ${alert.threshold_price.toLocaleString()}
                  </div>
                  {alert.last_triggered_at && (
                    <div className="alert-meta">
                      Last triggered: {new Date(alert.last_triggered_at).toLocaleString()}
                      {alert.last_price && ` at $${alert.last_price.toLocaleString()}`}
                    </div>
                  )}
                  {alert.trigger_count > 0 && (
                    <div className="alert-triggers">
                      🔔 Triggered {alert.trigger_count} time{alert.trigger_count !== 1 ? 's' : ''}
                    </div>
                  )}
                </div>
              </div>

              <div className="alert-actions">
                {!alert.enabled && (
                  <div className="alert-status triggered">
                    Triggered & Disabled
                  </div>
                )}
                {alert.enabled && (
                  <div className="alert-status active">
                    Active
                  </div>
                )}
                <button
                  className="edit-btn"
                  onClick={() => startEdit(alert)}
                  title="Edit alert"
                  disabled={!alert.enabled}
                >
                  ✏️
                </button>
                <button
                  className="delete-btn"
                  onClick={() => handleDelete(alert.id)}
                  title="Delete alert"
                >
                  🗑️
                </button>
              </div>
            </div>
          ))
        )}
      </div>
    </div>
  );
}

export default AlertManager;

