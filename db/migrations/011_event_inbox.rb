# frozen_string_literal: true

Sequel.migration do
  change do
    create_table(:event_inbox) do
      String :consumer
      String :event_id
      column :received_at, :timestamptz, default: Sequel::CURRENT_TIMESTAMP
      primary_key [:consumer, :event_id]
    end
    create_table(:event_failures) do
      String :consumer
      String :event_id
      String :reason, null: false
      column :event, :jsonb, null: false
      primary_key [:consumer, :event_id]
    end
  end
end
