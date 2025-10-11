# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2025_10_11_143054) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "alert_triggers", force: :cascade do |t|
    t.bigint "alert_id", null: false
    t.datetime "triggered_at", null: false
    t.decimal "price", precision: 20, scale: 8, null: false
    t.string "notification_status", default: "pending", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["alert_id", "triggered_at"], name: "index_alert_triggers_on_alert_id_and_triggered_at"
    t.index ["alert_id"], name: "index_alert_triggers_on_alert_id"
    t.index ["triggered_at"], name: "index_alert_triggers_on_triggered_at"
  end

  create_table "alerts", force: :cascade do |t|
    t.string "symbol", null: false
    t.decimal "threshold_price", precision: 20, scale: 8, null: false
    t.string "direction", null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "last_triggered_at"
    t.decimal "last_price", precision: 20, scale: 8
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["enabled", "symbol"], name: "index_alerts_on_enabled_and_symbol"
    t.index ["enabled"], name: "index_alerts_on_enabled"
    t.index ["symbol", "threshold_price", "direction"], name: "index_alerts_unique_constraint", unique: true
    t.index ["symbol"], name: "index_alerts_on_symbol"
  end

  create_table "notification_channels", force: :cascade do |t|
    t.string "channel_type", null: false
    t.string "name", null: false
    t.jsonb "config", default: {}, null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["channel_type"], name: "index_notification_channels_on_channel_type"
    t.index ["enabled"], name: "index_notification_channels_on_enabled"
  end

  add_foreign_key "alert_triggers", "alerts"
end
