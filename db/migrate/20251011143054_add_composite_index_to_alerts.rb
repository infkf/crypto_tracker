class AddCompositeIndexToAlerts < ActiveRecord::Migration[8.0]
  def change
    # Add composite index for the frequently-used query: WHERE enabled = true AND symbol = ?
    # This is hit on every price update for alert checking
    add_index :alerts, [ :enabled, :symbol ], name: 'index_alerts_on_enabled_and_symbol'
  end
end
