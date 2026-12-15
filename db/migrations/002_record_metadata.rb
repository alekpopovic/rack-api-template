# frozen_string_literal: true

Sequel.migration do
  up do
    run "ALTER TABLE records ALTER COLUMN payload TYPE jsonb USING payload::jsonb"
    alter_table(:records) do
      add_column :created_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      add_column :updated_at, :timestamptz, null: false, default: Sequel::CURRENT_TIMESTAMP
      add_column :deleted_at, :timestamptz
      add_column :lock_version, Integer, null: false, default: 1
      add_index [:tenant_id, :id], where: { deleted_at: nil }
    end
  end

  down do
    alter_table(:records) do
      drop_index [:tenant_id, :id]
      drop_column :lock_version
      drop_column :deleted_at
      drop_column :updated_at
      drop_column :created_at
    end
    run "ALTER TABLE records ALTER COLUMN payload TYPE text USING payload::text"
  end
end
