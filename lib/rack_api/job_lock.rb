# frozen_string_literal: true

module RackApi
  module JobLock
    class << self
      def try(db, name)
        db.synchronize do
          schema = db.get(Sequel.function(:current_schema))
          key = Digest::SHA256.hexdigest(JSON.generate([schema, name]))[0, 15].to_i(16)
          next false unless db.get(Sequel.function(:pg_try_advisory_lock, key))

          begin
            yield
            true
          ensure
            db.get(Sequel.function(:pg_advisory_unlock, key))
          end
        end
      end
    end
  end
end
