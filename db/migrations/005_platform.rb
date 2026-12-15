# frozen_string_literal: true

Sequel.migration do
  change do
    alter_table(:batch_jobs) do
      add_column :run_at, :timestamptz
      add_column :priority, Integer, default: 0, null: false
      add_column :depends_on, String
      add_index :depends_on
    end
    create_table(:request_receipts) do
      String :digest, primary_key: true
      String :result
      column :expires_at, :timestamptz, null: false
      index :expires_at
    end
    create_table(:managed_keys) do
      String :id, primary_key: true
      String :tenant_id, null: false
      String :digest, unique: true, null: false
      String :role, null: false
      column :expires_at, :timestamptz, null: false
      column :revoked_at, :timestamptz
      column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      index [:tenant_id, :expires_at]
    end
    create_table(:feature_flags) do
      String :name, primary_key: true
      TrueClass :enabled, null: false
    end
  end
end
