# frozen_string_literal: true

module V1
  class PortalController < ApplicationController
    def show
      serve("profile")
    end

    def create
      body = request.request_parameters
      action = body["action"]
      unless body.keys == ["action"] && %w[register issue revoke subscribe unsubscribe sandbox].include?(action)
        raise RackApi::Errors::ValidationError, { action: ["invalid"] }
      end
      serve(action)
    end

    private

    def serve(action)
      response.set_header("Cache-Control", "no-store")
      env = request.env
      tenant = env.fetch("rack_api.client")
      subject = env["rack_api.subject"]
      settings = env.fetch("rack_api.settings")
      unless subject && env.fetch("rack_api.key").allowed?("records:read") && !request.headers["Idempotency-Key"]
        raise RackApi::Errors::RequestError.new("Forbidden", status: 403, code: "FORBIDDEN")
      end

      if action == "issue" && !Array(env["rack_api.scopes"]).include?("records:read")
        raise RackApi::Errors::RequestError.new("Forbidden", status: 403, code: "FORBIDDEN")
      end
      owner = Digest::SHA256.hexdigest(JSON.generate([tenant, subject]))
      return render_success({ sandbox: true, tenant: tenant }) if action == "sandbox"

      usage = settings.plan(tenant)&.usage(settings.app_name)
      result = RackApi::Database.with_connection do |db|
        accounts = db[:developer_accounts]
        scope = accounts.where(owner: owner, tenant_id: tenant)
        db.transaction do
          accounts.insert_conflict.insert(owner: owner, tenant_id: tenant) if action == "register"
          row = scope.for_update.first
          raise RackApi::Errors::ValidationError, { action: ["register first"] } unless row

          keys = RackApi::KeyStore.new(db, settings)
          case action
          when "issue", "revoke"
            if row[:key_id] && db[:managed_keys].where(id: row[:key_id], tenant_id: tenant, revoked_at: nil).first
              keys.change(row[:key_id], rotate: false)
            end
            issued = keys.issue(tenant, "reader", scopes: "records:read") if action == "issue"
            scope.update(key_id: issued&.fetch(:id))
          when "subscribe", "unsubscribe"
            scope.update(subscription: action == "subscribe" ? "records" : nil)
          end
          scope.first.merge(issued: issued, usage: usage, limit: settings.client_limits.fetch(tenant, settings.client_limit))
        end
      end
      render_success(result)
    end
  end
end
