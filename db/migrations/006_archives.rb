# frozen_string_literal: true

Sequel.migration do
  up do
    [:audit_entries, :outbox_events].each do |source|
      run "CREATE TABLE #{source}_archive (LIKE #{source}) PARTITION BY RANGE (created_at)"
    end
  end

  down do
    drop_table(:audit_entries_archive, :outbox_events_archive)
  end
end
