class CreateAlerts < ActiveRecord::Migration[8.0]
  def change
    create_table :alerts do |t|
      t.string :symbol, null: false
      t.decimal :threshold_price, precision: 20, scale: 8, null: false
      t.string :direction, null: false
      t.boolean :enabled, default: true, null: false
      t.datetime :last_triggered_at
      t.decimal :last_price, precision: 20, scale: 8

      t.timestamps
    end

    add_index :alerts, :symbol
    add_index :alerts, :enabled
    add_index :alerts, [ :symbol, :threshold_price, :direction ], unique: true, name: 'index_alerts_unique_constraint'
  end
end
