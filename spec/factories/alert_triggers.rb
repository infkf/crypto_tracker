FactoryBot.define do
  factory :alert_trigger do
    association :alert
    triggered_at { Time.current }
    price { 45000.0 }
    notification_status { "pending" }

    trait :sent do
      notification_status { "sent" }
    end

    trait :failed do
      notification_status { "failed" }
    end
  end
end

