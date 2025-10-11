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
