# frozen_string_literal: true

module RackApi
  class KeyStore
    def initialize(db, settings)
      @keys = db[:managed_keys]
      @db = db
      @settings = settings
    end

    def issue(tenant, role, scopes: "*")
      raise ArgumentError unless scopes.match?(/\A(?:\*|[a-z_]+:[a-z_]+(?:,[a-z_]+:[a-z_]+){0,49})\z/)

      secret = SecureRandom.hex(32)
      row = { id: SecureRandom.uuid, tenant_id: tenant, role: role, scopes: scopes, expires_at: Time.now + @settings.key_days * 86_400 }
      @keys.insert(row.merge(digest: Digest::SHA256.hexdigest(secret)))
      row.merge(secret: secret)
    end

    def change(id, rotate:)
      @db.transaction do
        row = @keys.where(id: id, revoked_at: nil).for_update.first
        raise ArgumentError unless row

        @keys.where(id: id).update(revoked_at: Time.now)
        rotate ? issue(row[:tenant_id], row[:role], scopes: row[:scopes]) : { revoked: id }
      end
    end

    def lookup(secret: nil, id: nil)
      scope = @keys.where(revoked_at: nil).where { expires_at > Time.now }
      scope = scope.where(digest: Digest::SHA256.hexdigest(secret)) if secret
      scope = scope.where(id: id) if id
      row = scope.first if secret || id
      Access.new(row[:tenant_id], { "id" => row[:id], "role" => row[:role], "scopes" => row[:scopes].split(",") }) if row
    end
  end
end
