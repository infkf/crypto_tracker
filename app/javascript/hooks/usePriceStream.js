import { useState, useEffect } from 'react';
import cable from '../utils/cable';

// Hook to subscribe to real-time price updates via Action Cable
export function usePriceStream(symbol = null) {
  const [prices, setPrices] = useState({});
  const [connected, setConnected] = useState(false);

  useEffect(() => {
    const subscription = cable.subscriptions.create(
      { 
        channel: 'PriceChannel',
        symbol: symbol
      },
      {
        connected() {
          console.log('Connected to PriceChannel');
          setConnected(true);
        },

        disconnected() {
          console.log('Disconnected from PriceChannel');
          setConnected(false);
        },

        received(data) {
          // Update prices with new data
          setPrices(prev => ({
            ...prev,
            [data.symbol]: {
              price: data.price,
              timestamp: data.timestamp,
              data: data.data
            }
          }));
        }
      }
    );

    return () => {
      subscription.unsubscribe();
    };
  }, [symbol]);

  return { prices, connected };
}

