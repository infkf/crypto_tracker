FactoryBot.define do
  factory :notification_channel do
    channel_type { "browser" }
    name { "Browser Notifications" }
    config { {} }
    enabled { true }

    trait :disabled do
      enabled { false }
    end

    trait :log_channel do
      channel_type { "log" }
      name { "Log File" }
      config { { "log_path" => Rails.root.join("log", "alerts.log").to_s } }
    end

    trait :email_channel do
      channel_type { "email" }
      name { "Email Notifications" }
      config { { "recipient" => "user@example.com" } }
    end

    trait :telegram_channel do
      channel_type { "telegram" }
      name { "Telegram Notifications" }
      config { { "chat_id" => "123456789" } }
    end
  end
end
