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
  end

  describe 'associations' do
    it { should have_many(:alert_triggers).dependent(:destroy) }
  end

  describe 'scopes' do
    let!(:enabled_alert) { create(:alert, enabled: true) }
    let!(:disabled_alert) { create(:alert, :disabled) }

    it 'returns enabled alerts' do
      expect(Alert.enabled).to include(enabled_alert)
      expect(Alert.enabled).not_to include(disabled_alert)
    end
  end

  describe '#should_trigger?' do
    context 'with up direction' do
      let(:alert) { create(:alert, threshold_price: 45000, direction: 'up', last_price: 44000) }

      it 'returns true when price crosses above threshold' do
        expect(alert.should_trigger?(45100)).to be true
      end

      it 'returns false when price is still below threshold' do
        expect(alert.should_trigger?(44500)).to be false
      end

      it 'returns false when price is above but was already above' do
        alert.update(last_price: 45500)
        expect(alert.should_trigger?(45600)).to be false
      end
    end

    context 'with down direction' do
      let(:alert) { create(:alert, threshold_price: 45000, direction: 'down', last_price: 46000) }

      it 'returns true when price crosses below threshold' do
        expect(alert.should_trigger?(44900)).to be true
      end

      it 'returns false when price is still above threshold' do
        expect(alert.should_trigger?(45500)).to be false
      end
    end

    context 'when disabled' do
      let(:alert) { create(:alert, :disabled, last_price: 44000) }

      it 'returns false' do
        expect(alert.should_trigger?(45100)).to be false
      end
    end

    context 'with recent trigger (idempotency)' do
      let(:alert) { create(:alert, threshold_price: 45000, direction: 'up', last_price: 44000, last_triggered_at: 3.seconds.ago) }

      it 'returns false to prevent duplicate triggers within 5 seconds' do
        expect(alert.should_trigger?(45100)).to be false
      end

      it 'returns true after 5 seconds have passed' do
        alert.update(last_triggered_at: 6.seconds.ago)
        expect(alert.should_trigger?(45100)).to be true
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

    it 'updates last_price' do
      alert.record_trigger!(trigger_price)
      expect(alert.reload.last_price).to eq(trigger_price)
    end

    it 'creates an alert_trigger record' do
      expect {
        alert.record_trigger!(trigger_price)
      }.to change { alert.alert_triggers.count }.by(1)
    end

    it 'automatically disables the alert' do
      expect {
        alert.record_trigger!(trigger_price)
      }.to change { alert.reload.enabled }.from(true).to(false)
    end
  end
end

