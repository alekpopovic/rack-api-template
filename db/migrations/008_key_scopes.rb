# frozen_string_literal: true

Sequel.migration do
  change do
    alter_table(:managed_keys) do
      add_column :scopes, String, null: false, default: "*"
    end
  end
end
