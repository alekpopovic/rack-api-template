# frozen_string_literal: true

module RackApi
  class Billing
    def initialize(settings, client: nil)
      require "stripe"
      @settings = settings
      @client = client || Stripe::StripeClient.new(ENV.fetch("STRIPE_API_KEY")).v1
    end

    def checkout(tenant, tier, trial: 0, coupon: nil)
      return_url = ENV.fetch("BILLING_RETURN_URL")
      raise ArgumentError unless trial.zero? || trial.between?(1, 365)

      params = { customer: @settings.customers.fetch(tenant), mode: "subscription", success_url: return_url,
        cancel_url: return_url, line_items: [{ price: @settings.prices.fetch(tier), quantity: 1 }] }
      params[:subscription_data] = { trial_period_days: trial } if trial.positive?
      params[:discounts] = [{ coupon: coupon }] if coupon
      @client.checkout.sessions.create(params).url
    end

    def portal(tenant)
      @client.billing_portal.sessions.create(customer: @settings.customers.fetch(tenant), return_url: ENV.fetch("BILLING_RETURN_URL")).url
    end

    def meter(tenant, count, identifier)
      raise ArgumentError unless count.positive? && identifier.match?(/\A[\w-]{1,64}\z/)

      @client.billing.meter_events.create(event_name: "api_requests", identifier: "#{tenant}-#{identifier}",
        payload: { stripe_customer_id: @settings.customers.fetch(tenant), value: count.to_s })
    end

    def invoices(tenant)
      @client.invoices.list(customer: @settings.customers.fetch(tenant)).data.map { |invoice| invoice.to_h.slice(:id, :status, :currency, :amount_paid) }
    end

    def call(env)
      return [405, { "allow" => "POST" }, []] unless env["REQUEST_METHOD"] == "POST"

      body = env.fetch("rack.input").read(1_048_577)
      return [413, {}, []] if body.bytesize > 1_048_576

      Stripe::Webhook.construct_event(body, env["HTTP_STRIPE_SIGNATURE"].to_s, @settings.stripe_secret)
      event = JSON.parse(body)
      data = event.dig("data", "object")
      tenant = @settings.customers.key(data["customer"])
      Database.with_connection { |db| apply(db, tenant, event, data) } if tenant
      [204, {}, []]
    rescue Stripe::SignatureVerificationError, JSON::ParserError
      [400, {}, []]
    end

    private

    def apply(db, tenant, event, data)
      kind = event.fetch("type")
      occurred = event.fetch("created")
      db.transaction do
        inserted = db[:billing_events].insert_conflict.returning.insert(id: event.fetch("id"), tenant_id: tenant, kind: kind,
          occurred: occurred, currency: data["currency"], paid: kind == "invoice.paid" ? data.fetch("amount_paid") : 0)
        next if inserted.empty? || !kind.start_with?("customer.subscription.")

        status = data.fetch("status")
        price = data.dig("items", "data", 0, "price", "id")
        tier = @settings.prices.key(price) if %w[active trialing].include?(status)
        values = { tier: tier || "free", status: status, occurred: occurred }
        db[:subscriptions].insert_conflict(target: :tenant_id, update: values,
          update_where: Sequel[:subscriptions][:occurred] <= occurred).insert(values.merge(tenant_id: tenant))
      end
    end
  end
end
