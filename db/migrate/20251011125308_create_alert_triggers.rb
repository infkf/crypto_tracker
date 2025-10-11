class CreateAlertTriggers < ActiveRecord::Migration[8.0]
  def change
    create_table :alert_triggers do |t|
      t.references :alert, null: false, foreign_key: true
      t.datetime :triggered_at, null: false
      t.decimal :price, precision: 20, scale: 8, null: false
      t.string :notification_status, default: 'pending', null: false

      t.timestamps
    end

    add_index :alert_triggers, :triggered_at
    add_index :alert_triggers, [ :alert_id, :triggered_at ]
  end
end
