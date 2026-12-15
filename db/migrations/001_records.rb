# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:records) do
      primary_key :id
      String :tenant_id, null: false
      String :external_id, null: false
      String :payload, text: true, null: false
      unique [:tenant_id, :external_id]
    end
  end
end
