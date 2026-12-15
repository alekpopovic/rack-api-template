# frozen_string_literal: true

Sequel.migration do
  change do
    alter_table(:outbox_events) do
      add_column :destination, String, null: false, default: "default"
      add_index [:state, :finished_at]
    end
    create_table(:audit_entries) do
      primary_key :id, type: :Bignum
      String :tenant_id, null: false
      String :key_id, null: false
      String :operation, null: false
      String :request_id, null: false
      Integer :status, null: false
      column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      index [:tenant_id, :key_id, :created_at]
    end
    create_table(:batch_jobs) do
      String :id, primary_key: true
      String :tenant_id, null: false
      String :fingerprint, null: false
      column :items, :jsonb, null: false
      String :state, null: false, default: "queued"
      Integer :processed, null: false, default: 0
      Integer :matched, null: false, default: 0
      Integer :attempts, null: false, default: 0
      column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      column :updated_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      index [:tenant_id, :fingerprint], unique: true, where: Sequel.lit("state IN ('queued','running')")
      index [:state, :updated_at]
    end
    create_table(:job_transitions) do
      primary_key :id
      foreign_key :job_id, :batch_jobs, type: String, null: false, on_delete: :cascade
      String :state, null: false
      column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      index :job_id
    end
  end
end
