# frozen_string_literal: true

module Records
  class Delete < Write
    def call(id:, version:)
      @repository.change(id, version, "deleted") { { deleted_at: Sequel::CURRENT_TIMESTAMP } }
    end
  end
end
