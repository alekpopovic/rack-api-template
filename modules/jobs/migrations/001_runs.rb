# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:workflow_runs) do
      String :tenant, null: false
      String :id, null: false
      primary_key [:tenant, :id]
      String :definition, text: true, null: false
      String :progress, text: true, null: false
      TrueClass :paused, default: false, null: false
      TrueClass :finished, default: false, null: false
      column :updated_at, :timestamptz, default: Sequel::CURRENT_TIMESTAMP, null: false
      index [:finished, :paused, :updated_at]
    end
  end
end
