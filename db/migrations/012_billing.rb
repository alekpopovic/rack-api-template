# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:billing_events) do
      String :id, primary_key: true
      String :tenant_id, null: false
      String :kind, null: false
      String :currency
      Bignum :paid, null: false
      Bignum :occurred, null: false
      index [:tenant_id, :occurred]
    end
    create_table(:subscriptions) do
      String :tenant_id, primary_key: true
      String :tier, null: false
      String :status, null: false
      Bignum :occurred, null: false
    end
  end
end
