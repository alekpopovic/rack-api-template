# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:outbox_events) do
      String :id, primary_key: true
      column :payload, :jsonb, null: false
      String :state, default: "pending", null: false
      Integer :attempts, default: 0, null: false
      column :available_at, :timestamptz, default: Sequel::CURRENT_TIMESTAMP, null: false
      column :created_at, :timestamptz, default: Sequel::CURRENT_TIMESTAMP, null: false
      column :finished_at, :timestamptz
      index [:state, :available_at]
    end
    create_table(:delivery_attempts) do
      primary_key :id
      foreign_key :event_id, :outbox_events, type: String, on_delete: :cascade
      String :outcome, null: false
      column :created_at, :timestamptz, default: Sequel::CURRENT_TIMESTAMP, null: false
      index :event_id
    end
  end
end
