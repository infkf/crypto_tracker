require 'rails_helper'

RSpec.describe PriceChannel, type: :channel do
  describe '#subscribed' do
    it 'subscribes to general prices stream' do
      subscribe

      expect(subscription).to be_confirmed
      expect(subscription).to have_stream_from('prices')
    end

    context 'with symbol parameter' do
      it 'subscribes to symbol-specific stream' do
        subscribe(symbol: 'BTCUSDT')

        expect(subscription).to be_confirmed
        expect(subscription).to have_stream_from('prices')
        expect(subscription).to have_stream_from('prices:BTCUSDT')
      end

      it 'upcases the symbol' do
        subscribe(symbol: 'btcusdt')

        expect(subscription).to have_stream_from('prices:BTCUSDT')
      end
    end

    context 'without symbol parameter' do
      it 'only subscribes to general stream' do
        subscribe

        expect(subscription).to have_stream_from('prices')
        # Should only have one stream when no symbol is provided
        expect(subscription.streams).to eq([ 'prices' ])
      end
    end
  end

  describe '#unsubscribed' do
    it 'handles unsubscribe' do
      subscribe
      expect { unsubscribe }.not_to raise_error
    end
  end

  describe '#follow' do
    before { subscribe }

    it 'subscribes to a specific symbol stream' do
      perform :follow, symbol: 'ETHUSDT'

      expect(subscription).to have_stream_from('prices:ETHUSDT')
    end

    it 'upcases the symbol' do
      perform :follow, symbol: 'ethusdt'

      expect(subscription).to have_stream_from('prices:ETHUSDT')
    end

    it 'handles missing symbol gracefully' do
      expect { perform :follow, symbol: nil }.not_to raise_error
    end

    it 'handles empty symbol gracefully' do
      expect { perform :follow, symbol: '' }.not_to raise_error
    end
  end
end
