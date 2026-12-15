# frozen_string_literal: true

class RecordSerializer
  class << self
    def call(row)
      row.slice(:external_id, :payload, :lock_version, :created_at, :updated_at, :deleted_at)
    end
  end
end
