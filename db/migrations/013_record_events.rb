# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:record_events) do
      primary_key :id, type: :Bignum
      String :tenant_id, null: false
      String :external_id, null: false
      String :action, null: false
      Integer :version, null: false
      column :payload, :jsonb
      column :created_at, :timestamptz, default: Sequel::CURRENT_TIMESTAMP, null: false
      index [:tenant_id, :external_id, :id]
    end
  end
end
