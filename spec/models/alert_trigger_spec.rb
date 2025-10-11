require 'rails_helper'

RSpec.describe AlertTrigger, type: :model do
  describe 'associations' do
    it { should belong_to(:alert) }
  end

  describe 'validations' do
    it { should validate_presence_of(:triggered_at) }
    it { should validate_presence_of(:price) }
    it { should validate_numericality_of(:price).is_greater_than(0) }
    it { should validate_presence_of(:notification_status) }
    it { should validate_inclusion_of(:notification_status).in_array(%w[pending sent failed]) }

    it 'rejects invalid notification status' do
      trigger = build(:alert_trigger, notification_status: 'invalid')
      expect(trigger).not_to be_valid
      expect(trigger.errors[:notification_status]).to be_present
    end

    it 'rejects negative price' do
      trigger = build(:alert_trigger, price: -100)
      expect(trigger).not_to be_valid
      expect(trigger.errors[:price]).to be_present
    end

    it 'rejects zero price' do
      trigger = build(:alert_trigger, price: 0)
      expect(trigger).not_to be_valid
      expect(trigger.errors[:price]).to be_present
    end
  end

  describe 'scopes' do
    let(:alert) { create(:alert) }
    let!(:trigger1) { create(:alert_trigger, alert: alert, triggered_at: 3.hours.ago, notification_status: 'sent') }
    let!(:trigger2) { create(:alert_trigger, alert: alert, triggered_at: 1.hour.ago, notification_status: 'pending') }
    let!(:trigger3) { create(:alert_trigger, alert: alert, triggered_at: 2.hours.ago, notification_status: 'failed') }

    describe '.recent' do
      it 'returns triggers in descending order' do
        expect(AlertTrigger.recent).to eq([ trigger2, trigger3, trigger1 ])
      end
    end

    describe '.pending' do
      it 'returns only pending triggers' do
        expect(AlertTrigger.pending).to eq([ trigger2 ])
      end
    end

    describe '.sent' do
      it 'returns only sent triggers' do
        expect(AlertTrigger.sent).to eq([ trigger1 ])
      end
    end

    describe '.failed' do
      it 'returns only failed triggers' do
        expect(AlertTrigger.failed).to eq([ trigger3 ])
      end
    end
  end

  describe '#mark_as_sent!' do
    let(:trigger) { create(:alert_trigger, notification_status: 'pending') }

    it 'updates status to sent' do
      expect {
        trigger.mark_as_sent!
      }.to change { trigger.notification_status }.from('pending').to('sent')
    end

    it 'persists the change' do
      trigger.mark_as_sent!
      expect(trigger.reload.notification_status).to eq('sent')
    end
  end

  describe '#mark_as_failed!' do
    let(:trigger) { create(:alert_trigger, notification_status: 'pending') }

    it 'updates status to failed' do
      expect {
        trigger.mark_as_failed!
      }.to change { trigger.notification_status }.from('pending').to('failed')
    end

    it 'persists the change' do
      trigger.mark_as_failed!
      expect(trigger.reload.notification_status).to eq('failed')
    end
  end
end
