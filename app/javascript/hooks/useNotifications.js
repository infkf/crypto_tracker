import { useState, useEffect, useCallback } from 'react';
import cable from '../utils/cable';

// Hook to handle browser notifications
export function useNotifications() {
  const [permission, setPermission] = useState(
    typeof Notification !== 'undefined' ? Notification.permission : 'denied'
  );
  const [notifications, setNotifications] = useState([]);

  // Request notification permission
  const requestPermission = useCallback(async () => {
    if (typeof Notification === 'undefined') {
      console.warn('Browser does not support notifications');
      return false;
    }

    if (Notification.permission === 'granted') {
      return true;
    }

    try {
      const result = await Notification.requestPermission();
      setPermission(result);
      return result === 'granted';
    } catch (error) {
      console.error('Error requesting notification permission:', error);
      return false;
    }
  }, []);

  // Show browser notification
  const showNotification = useCallback((title, options = {}) => {
    if (typeof Notification === 'undefined') {
      console.warn('Browser does not support notifications');
      return null;
    }

    if (Notification.permission !== 'granted') {
      console.warn('Notification permission not granted');
      return null;
    }

    try {
      const notification = new Notification(title, {
        icon: '/icon.png',
        badge: '/icon.png',
        ...options
      });

      return notification;
    } catch (error) {
      console.error('Error showing notification:', error);
      return null;
    }
  }, []);

  // Subscribe to notification channel
  useEffect(() => {
    const subscription = cable.subscriptions.create(
      { channel: 'AlertNotificationChannel' },
      {
        connected() {
          console.log('Connected to AlertNotificationChannel');
        },

        disconnected() {
          console.log('Disconnected from AlertNotificationChannel');
        },

        received(message) {
          if (message.type === 'alert') {
            const { data } = message;
            
            // Add to in-app notifications
            setNotifications(prev => [data, ...prev].slice(0, 50)); // Keep last 50

            // Show browser notification
            showNotification(data.title, {
              body: data.message,
              tag: `alert-${data.alert_id}`,
              data: data
            });
          }
        }
      }
    );

    return () => {
      subscription.unsubscribe();
    };
  }, [showNotification]);

  // Clear all notifications
  const clearNotifications = useCallback(() => {
    setNotifications([]);
  }, []);

  // Remove a specific notification
  const removeNotification = useCallback((alertId) => {
    setNotifications(prev => prev.filter(n => n.alert_id !== alertId));
  }, []);

  return {
    permission,
    requestPermission,
    showNotification,
    notifications,
    clearNotifications,
    removeNotification
  };
}

