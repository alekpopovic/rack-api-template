# frozen_string_literal: true

Sequel.migration do
  change do
    alter_table(:batch_jobs) do
      add_column :paused, TrueClass, default: false, null: false
      add_index [:tenant_id, :created_at]
    end
    create_table(:job_edges) do
      foreign_key :child, :batch_jobs, type: String, on_delete: :cascade
      foreign_key :parent, :batch_jobs, type: String
      String :expected, null: false
      primary_key [:child, :parent]
      index :parent
    end
    create_table(:batch_limits) do
      String :tenant_id, primary_key: true
      Integer :slots, null: false
      Integer :per_minute, null: false
    end
    create_table(:batch_schedules) do
      String :tenant_id
      String :item
      String :cron, null: false
      column :due, :timestamptz, null: false
      primary_key [:tenant_id, :item]
    end
  end
end
