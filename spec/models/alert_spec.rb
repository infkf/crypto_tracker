require 'rails_helper'

RSpec.describe Alert, type: :model do
  describe 'validations' do
    subject { build(:alert) }

    it { should validate_presence_of(:symbol) }
    it { should validate_presence_of(:threshold_price) }
    it { should validate_presence_of(:direction) }
    it { should validate_numericality_of(:threshold_price).is_greater_than(0) }
    it { should validate_inclusion_of(:direction).in_array(%w[up down]) }

    it 'validates symbol format' do
      alert = build(:alert, symbol: 'btc123')
      expect(alert).not_to be_valid
      expect(alert.errors[:symbol]).to include('must be uppercase letters only')
    end

    it 'validates uniqueness of symbol, threshold_price, and direction' do
      create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up')
      duplicate = build(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up')
      
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:symbol]).to be_present
    end

    it 'allows same symbol with different threshold' do
      create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up')
      different = build(:alert, symbol: 'BTCUSDT', threshold_price: 50000, direction: 'up')
      
      expect(different).to be_valid
    end

    it 'allows same symbol with different direction' do
      create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up')
      different = build(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'down')
      
      expect(different).to be_valid
    end

    it 'normalizes symbol to uppercase' do
      alert = create(:alert, symbol: 'btcusdt')
      expect(alert.symbol).to eq('BTCUSDT')
    end
  end

  describe 'associations' do
    it { should have_many(:alert_triggers).dependent(:destroy) }
  end

  describe 'scopes' do
    let!(:enabled_alert) { create(:alert, enabled: true) }
    let!(:disabled_alert) { create(:alert, :disabled) }

    describe '.enabled' do
      it 'returns enabled alerts' do
        expect(Alert.enabled).to include(enabled_alert)
        expect(Alert.enabled).not_to include(disabled_alert)
      end
    end

    describe '.for_symbol' do
      let!(:btc_alert) { create(:alert, symbol: 'BTCUSDT') }
      let!(:eth_alert) { create(:alert, symbol: 'ETHUSDT') }

      it 'returns alerts for specific symbol' do
        expect(Alert.for_symbol('BTCUSDT')).to include(btc_alert)
        expect(Alert.for_symbol('BTCUSDT')).not_to include(eth_alert)
      end

      it 'upcases the symbol' do
        expect(Alert.for_symbol('btcusdt')).to include(btc_alert)
      end
    end

    describe '.up_direction' do
      let!(:up_alert) { create(:alert, direction: 'up') }
      let!(:down_alert) { create(:alert, direction: 'down') }

      it 'returns only up alerts' do
        expect(Alert.up_direction).to include(up_alert)
        expect(Alert.up_direction).not_to include(down_alert)
      end
    end

    describe '.down_direction' do
      let!(:up_alert) { create(:alert, direction: 'up') }
      let!(:down_alert) { create(:alert, direction: 'down') }

      it 'returns only down alerts' do
        expect(Alert.down_direction).to include(down_alert)
        expect(Alert.down_direction).not_to include(up_alert)
      end
    end
  end

  describe '#should_trigger?' do
    context 'with up direction' do
      let(:alert) { create(:alert, threshold_price: 45000, direction: 'up') }

      context 'with no baseline price' do
        it 'returns false even if current price is above threshold' do
          # No last_price set - can't detect crossing without baseline
          expect(alert.should_trigger?(45100)).to be false
        end

        it 'returns false when price is below threshold' do
          expect(alert.should_trigger?(44000)).to be false
        end
      end

      context 'with baseline price set' do
        before do
          # Set last_price in Redis to establish baseline
          alert.set_last_price_in_redis(44000)
        end

        it 'returns true when price crosses above threshold' do
          expect(alert.should_trigger?(45100)).to be true
        end

        it 'returns false when price is still below threshold' do
          expect(alert.should_trigger?(44500)).to be false
        end

        it 'returns false when price is above but was already above' do
          alert.set_last_price_in_redis(45500)
          expect(alert.should_trigger?(45600)).to be false
        end
      end
    end

    context 'with down direction' do
      let(:alert) { create(:alert, threshold_price: 45000, direction: 'down') }

      context 'with no baseline price' do
        it 'returns false even if current price is below threshold' do
          # No last_price set - can't detect crossing without baseline
          expect(alert.should_trigger?(44000)).to be false
        end

        it 'returns false when price is above threshold' do
          expect(alert.should_trigger?(46000)).to be false
        end
      end

      context 'with baseline price set' do
        before do
          # Set last_price in Redis to establish baseline
          alert.set_last_price_in_redis(46000)
        end

        it 'returns true when price crosses below threshold' do
          expect(alert.should_trigger?(44900)).to be true
        end

        it 'returns false when price is still above threshold' do
          expect(alert.should_trigger?(45500)).to be false
        end

        it 'returns false when price is below but was already below' do
          alert.set_last_price_in_redis(44000)
          expect(alert.should_trigger?(43900)).to be false
        end
      end
    end

    context 'when disabled' do
      let(:alert) { create(:alert, :disabled) }

      before do
        alert.set_last_price_in_redis(44000)
      end

      it 'returns false' do
        expect(alert.should_trigger?(45100)).to be false
      end
    end

    context 'with recent trigger (idempotency)' do
      let(:alert) { create(:alert, threshold_price: 45000, direction: 'up', last_triggered_at: 3.seconds.ago) }

      before do
        alert.set_last_price_in_redis(44000)
      end

      it 'returns false to prevent duplicate triggers within 5 seconds' do
        expect(alert.should_trigger?(45100)).to be false
      end

      it 'returns true after 5 seconds have passed' do
        alert.update(last_triggered_at: 6.seconds.ago)
        expect(alert.should_trigger?(45100)).to be true
      end
    end

    context 'with nil current price' do
      let(:alert) { create(:alert) }

      it 'returns false' do
        expect(alert.should_trigger?(nil)).to be false
      end
    end

    context 'with invalid direction (edge case)' do
      let(:alert) { create(:alert, threshold_price: 45000) }

      before do
        alert.set_last_price_in_redis(44000)
        # Directly bypass validation to test the else branch
        alert.update_column(:direction, 'invalid')
      end

      it 'returns false for invalid direction' do
        expect(alert.should_trigger?(45100)).to be false
      end
    end
  end

  describe '#record_trigger!' do
    let(:alert) { create(:alert, enabled: true) }
    let(:trigger_price) { 45100.0 }

    it 'updates last_triggered_at' do
      expect {
        alert.record_trigger!(trigger_price)
      }.to change { alert.reload.last_triggered_at }.from(nil)
    end

    it 'updates last_price in database' do
      alert.record_trigger!(trigger_price)
      expect(alert.reload.last_price).to eq(trigger_price)
    end

    it 'updates last_price in Redis cache' do
      alert.record_trigger!(trigger_price)
      expect(alert.get_last_price_from_redis).to eq(trigger_price)
    end

    it 'creates an alert_trigger record' do
      expect {
        alert.record_trigger!(trigger_price)
      }.to change { alert.alert_triggers.count }.by(1)
    end

    it 'keeps the alert enabled for future triggers' do
      expect {
        alert.record_trigger!(trigger_price)
      }.not_to change { alert.reload.enabled }
      
      expect(alert.reload.enabled).to be true
    end

    it 'sets trigger notification status to pending' do
      alert.record_trigger!(trigger_price)
      trigger = alert.alert_triggers.last
      expect(trigger.notification_status).to eq('pending')
    end
  end

  describe '#update_last_price' do
    let(:alert) { create(:alert) }

    it 'stores the price in Redis' do
      alert.update_last_price(50000.0)
      expect(alert.get_last_price_from_redis).to eq(50000.0)
    end

    it 'does not write to the database' do
      expect {
        alert.update_last_price(50000.0)
      }.not_to change { alert.reload.last_price }
    end
  end

  describe 'Redis methods' do
    let(:alert) { create(:alert) }

    describe '#set_last_price_in_redis and #get_last_price_from_redis' do
      it 'stores and retrieves price from Redis' do
        alert.set_last_price_in_redis(45123.45)
        expect(alert.get_last_price_from_redis).to eq(BigDecimal('45123.45'))
      end

      it 'returns nil when no price is set' do
        expect(alert.get_last_price_from_redis).to be_nil
      end

      it 'handles BigDecimal precision correctly' do
        price = BigDecimal('45123.456789')
        alert.set_last_price_in_redis(price)
        expect(alert.get_last_price_from_redis).to eq(price)
      end
    end

    describe '#cleanup_redis_keys' do
      it 'removes Redis key when alert is destroyed' do
        alert.set_last_price_in_redis(50000)
        expect(alert.get_last_price_from_redis).to eq(50000)

        alert.destroy

        # Key should be cleaned up
        expect(alert.get_last_price_from_redis).to be_nil
      end

      it 'handles Redis errors gracefully' do
        alert.set_last_price_in_redis(50000)
        
        allow_any_instance_of(Redis).to receive(:del).and_raise(Redis::BaseError)

        expect { alert.destroy }.not_to raise_error
      end
    end

    describe 'error handling' do
      it 'handles Redis errors in get_last_price_from_redis' do
        allow_any_instance_of(Redis).to receive(:get).and_raise(Redis::BaseError)

        result = alert.get_last_price_from_redis
        expect(result).to be_nil
      end

      it 'handles Redis errors in set_last_price_in_redis' do
        allow_any_instance_of(Redis).to receive(:setex).and_raise(Redis::BaseError)

        expect { alert.set_last_price_in_redis(50000) }.not_to raise_error
      end
    end
  end

  describe 'WebSocket notifications' do
    let(:redis) { instance_double(Redis) }

    before do
      allow(Redis).to receive(:new).and_return(redis)
      allow(redis).to receive(:close)
      allow(redis).to receive(:publish) # Allow publish by default
      allow(redis).to receive(:get) # Allow get for Redis operations
      allow(redis).to receive(:setex) # Allow setex for Redis operations
      allow(redis).to receive(:del) # Allow del for cleanup operations
    end

    context 'on create' do
      it 'notifies WebSocket client' do
        expect(redis).to receive(:publish).with("websocket:reload", "alert_changed")

        create(:alert)
      end
    end

    context 'on update' do
      it 'notifies WebSocket when symbol changes' do
        alert = create(:alert, symbol: 'BTCUSDT', enabled: true)

        expect(redis).to receive(:publish).with("websocket:reload", "alert_changed")

        alert.update(symbol: 'ETHUSDT')
      end

      it 'notifies WebSocket when enabled status changes' do
        alert = create(:alert, symbol: 'BTCUSDT', enabled: true)

        expect(redis).to receive(:publish).with("websocket:reload", "alert_changed")

        alert.update(enabled: false)
      end

      it 'does NOT notify WebSocket when only last_triggered_at changes' do
        alert = create(:alert)

        expect(redis).not_to receive(:publish).with("websocket:reload", "alert_changed")

        alert.update(last_triggered_at: Time.current)
      end

      it 'does NOT notify WebSocket when only threshold_price changes' do
        alert = create(:alert)

        expect(redis).not_to receive(:publish).with("websocket:reload", "alert_changed")

        alert.update(threshold_price: 50000)
      end

      it 'does NOT notify WebSocket when only last_price changes' do
        alert = create(:alert)

        expect(redis).not_to receive(:publish).with("websocket:reload", "alert_changed")

        alert.update(last_price: 50000)
      end
    end

    context 'on destroy' do
      it 'notifies WebSocket client' do
        alert = create(:alert)

        expect(redis).to receive(:publish).with("websocket:reload", "alert_changed")

        alert.destroy
      end
    end

    context 'on update_last_price' do
      it 'does NOT trigger database commit or WebSocket notification' do
        alert = create(:alert)

        # After creation, clear expectations and set new ones
        allow(redis).to receive(:get).and_return(nil)
        allow(redis).to receive(:setex)

        # This should NOT trigger a WebSocket notification
        expect(redis).not_to receive(:publish).with("websocket:reload", "alert_changed")

        # This only writes to Redis, not database
        alert.update_last_price(50000)

        # Verify it would be in Redis (mock returns nil, but setex was called)
        expect(redis).to have_received(:setex)

        # Verify it's NOT in database
        expect(alert.reload.last_price).to be_nil
      end
    end
  end
end
