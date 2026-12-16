# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:developer_accounts) do
      String :owner, primary_key: true
      String :tenant_id, null: false
      String :key_id
      String :subscription
    end
  end
end
