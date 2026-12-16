# frozen_string_literal: true

module RackApi
  class Revenue
    def initialize
      @totals = Hash.new { |hash, currency| hash[currency] = { mrr: 0.to_r, active: 0, failed: 0, excluded: 0 } }
    end

    def ingest(subscription)
      row = @totals[subscription.fetch(:currency)]
      case subscription.fetch(:status)
      when "past_due", "unpaid"
        row[:failed] += 1
      when "active"
        row[:active] += 1
        items = subscription.fetch(:items)
        if items[:has_more]
          row[:excluded] += 1
          return
        end
        items.fetch(:data).each do |item|
          price = item.fetch(:price)
          recurring = price.fetch(:recurring) || {}
          period = { "month" => 1, "year" => 12 }[recurring[:interval]]
          if period && price[:unit_amount] && recurring[:usage_type] != "metered"
            amount = price.fetch(:unit_amount) * item.fetch(:quantity, 1)
            row[:mrr] += Rational(amount, period * recurring.fetch(:interval_count, 1))
          else
            row[:excluded] += 1
          end
        end
      end
    end

    def report
      @totals.map do |currency, row|
        monthly = row.fetch(:mrr)
        row.except(:mrr).merge(currency: currency, mrr_minor: monthly.round, arr_minor: (monthly * 12).round)
      end
    end
  end
end
