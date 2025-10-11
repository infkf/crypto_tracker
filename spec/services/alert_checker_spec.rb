require 'rails_helper'

RSpec.describe AlertChecker do
  let(:symbol) { 'BTCUSDT' }
  let(:current_price) { 45100.0 }

  describe '.check' do
    context 'when alert should trigger' do
      let!(:alert) { create(:alert, symbol: symbol, threshold_price: 45000, direction: 'up', enabled: true) }

      before do
        # Set last_price in Redis instead of database
        alert.set_last_price_in_redis(44000)
      end

      it 'records the trigger' do
        expect {
          AlertChecker.check(symbol, current_price)
        }.to change { alert.alert_triggers.count }.by(1)
      end

      it 'updates last_triggered_at' do
        AlertChecker.check(symbol, current_price)
        expect(alert.reload.last_triggered_at).to be_present
      end

      it 'keeps the alert enabled for future triggers' do
        AlertChecker.check(symbol, current_price)
        expect(alert.reload.enabled).to be true
      end
    end

    context 'when alert should not trigger' do
      let!(:alert) { create(:alert, symbol: symbol, threshold_price: 45000, direction: 'up', enabled: true) }
      let(:below_threshold) { 44500.0 }

      before do
        # Set last_price in Redis instead of database
        alert.set_last_price_in_redis(44000)
      end

      it 'does not create trigger' do
        expect {
          AlertChecker.check(symbol, below_threshold)
        }.not_to change { alert.alert_triggers.count }
      end

      it 'updates last_price in Redis' do
        AlertChecker.check(symbol, below_threshold)
        expect(alert.get_last_price_from_redis).to eq(below_threshold)
      end

      it 'does not write last_price to database' do
        expect {
          AlertChecker.check(symbol, below_threshold)
        }.not_to change { alert.reload.last_price }
      end
    end

    context 'when alert is disabled' do
      let!(:alert) { create(:alert, :disabled, symbol: symbol) }

      it 'does not check the alert' do
        expect {
          AlertChecker.check(symbol, current_price)
        }.not_to change { alert.alert_triggers.count }
      end

      it 'does not update last_price' do
        alert.set_last_price_in_redis(44000)
        
        AlertChecker.check(symbol, current_price)
        
        expect(alert.get_last_price_from_redis).to eq(44000)
      end
    end

    context 'with different symbols' do
      let!(:btc_alert) { create(:alert, symbol: 'BTCUSDT', threshold_price: 45000, direction: 'up', enabled: true) }
      let!(:eth_alert) { create(:alert, symbol: 'ETHUSDT', threshold_price: 3000, direction: 'up', enabled: true) }

      before do
        btc_alert.set_last_price_in_redis(44000)
        eth_alert.set_last_price_in_redis(2900)
      end

      it 'only checks alerts for the specified symbol' do
        AlertChecker.check('BTCUSDT', 45100)
        
        expect(btc_alert.alert_triggers.count).to eq(1)
        expect(eth_alert.alert_triggers.count).to eq(0)
      end
    end

    context 'when check_alert raises an error' do
      let!(:alert) { create(:alert, symbol: symbol, enabled: true) }

      before do
        alert.set_last_price_in_redis(44000)
      end

      it 'handles error gracefully and continues' do
        allow(alert).to receive(:should_trigger?).and_raise(StandardError, 'Redis error')
        allow(Alert).to receive_message_chain(:enabled, :for_symbol).and_return([alert])

        expect { AlertChecker.check(symbol, current_price) }.not_to raise_error
      end
    end

    context 'with concurrent checks (race condition)' do
      let!(:alert) { create(:alert, symbol: symbol, threshold_price: 45000, direction: 'up', enabled: true) }

      before do
        # Set last_price in Redis instead of database
        alert.set_last_price_in_redis(44000)
      end

      it 'only triggers once with database locking' do
        # Simulate concurrent checks
        threads = 3.times.map do
          Thread.new { AlertChecker.check(symbol, current_price) }
        end
        threads.each(&:join)

        # Should only create one trigger due to locking + 5-second cooldown
        expect(alert.alert_triggers.count).to eq(1)
        expect(alert.reload.enabled).to be true
      end
    end
  end
end
