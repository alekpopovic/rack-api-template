# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:table_sizes) do
      Date :day
      String :relation
      Bignum :bytes, null: false
      primary_key [:day, :relation]
    end
  end
end
