# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:operator_activity) do
      String :fingerprint, primary_key: true
      String :actor, null: false
      String :role, null: false
      column :seen, :timestamptz, null: false
      index :seen
    end
    alter_table(:audit_entries) { add_index :created_at }
  end
end
