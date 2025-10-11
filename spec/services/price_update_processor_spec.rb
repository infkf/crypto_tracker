require "rails_helper"

RSpec.describe PriceUpdateProcessor do
  let(:redis) { instance_double(Redis) }
  let(:timestamp) { Time.current.to_i }
  let(:data) { { high: 51_000, low: 49_000 } }

  before do
    allow(Redis).to receive(:new).and_return(redis)
    allow(redis).to receive(:setex)
    allow(redis).to receive(:close)
  end

  describe "#process" do
    subject(:processor) { described_class.new }

    before do
      allow(ActionCable.server).to receive(:broadcast)
      allow(AlertChecker).to receive(:check)
    end

    it "caches fresh and stale prices" do
      processor.process(symbol: "BTCUSDT", price: 50_000.0, timestamp: timestamp, data: data)

      expect(redis).to have_received(:setex).with("price:BTCUSDT", 60, anything)
      expect(redis).to have_received(:setex).with("stale_price:BTCUSDT", 3600, anything)
    end

    it "broadcasts updates over Action Cable" do
      processor.process(symbol: "BTCUSDT", price: 50_000.0, timestamp: timestamp, data: data)

      expect(ActionCable.server).to have_received(:broadcast).with(
        "prices",
        hash_including(symbol: "BTCUSDT", price: 50_000.0, timestamp: timestamp, data: data)
      )
    end

    it "notifies the alert checker" do
      processor.process(symbol: "BTCUSDT", price: 50_000.0, timestamp: timestamp, data: data)

      expect(AlertChecker).to have_received(:check).with("BTCUSDT", 50_000.0)
    end

    it "ignores updates without symbol or price" do
      processor.process(symbol: nil, price: 50_000.0, timestamp: timestamp, data: data)
      processor.process(symbol: "BTCUSDT", price: nil, timestamp: timestamp, data: data)

      expect(redis).not_to have_received(:setex)
      expect(ActionCable.server).not_to have_received(:broadcast)
      expect(AlertChecker).not_to have_received(:check)
    end

    it "logs caching errors but continues" do
      allow(redis).to receive(:setex).and_raise(Redis::BaseError, "boom")

      expect { processor.process(symbol: "BTCUSDT", price: 50_000.0, timestamp: timestamp, data: data) }.not_to raise_error

      expect(ActionCable.server).to have_received(:broadcast)
      expect(AlertChecker).to have_received(:check)
    end
  end

  describe "#close" do
    it "closes the redis connection" do
      processor = described_class.new
      processor.close

      expect(redis).to have_received(:close)
    end
  end
end
