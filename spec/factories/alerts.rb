FactoryBot.define do
  factory :alert do
    symbol { %w[BTCUSDT ETHUSDT BNBUSDT ADAUSDT SOLUSDT XRPUSDT DOTUSDT MATICUSDT].sample }
    sequence(:threshold_price) { |n| 40000.0 + (n * 1000) }
    direction { "up" }
    enabled { true }

    trait :disabled do
      enabled { false }
    end

    trait :down_direction do
      direction { "down" }
    end

    trait :with_last_price do
      last_price { 44000.0 }
    end

    trait :triggered do
      last_triggered_at { 1.hour.ago }
      last_price { 45100.0 }
    end
  end
end

