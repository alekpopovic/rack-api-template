# frozen_string_literal: true

require "graphql"

module Protocols
  class Identifiers < GraphQL::Dataloader::Source
    def initialize(repository)
      @repository = repository
    end

    def fetch(ids)
      rows = @repository.list(limit: ids.length, in: ids.join(",")).to_h { |row| [row[:external_id], row[:external_id]] }
      ids.map { |id| rows[id] }
    end
  end

  class Query < GraphQL::Schema::Object
    field :record, String do
      argument :id, String
    end

    def record(id:)
      raise GraphQL::ExecutionError, "Invalid id" unless id.match?(/\A[\w-]{1,128}\z/)

      dataloader.with(Identifiers, context.fetch(:repository)).load(id)
    end
  end

  class Subscription < GraphQL::Schema::Object
    field :notifications, String, null: true

    def notifications
      issuer = context[:notification_token]
      raise GraphQL::ExecutionError, "Realtime access required" unless issuer

      issuer.call
    end
  end

  class CentrifugoSubscriptions < GraphQL::Subscriptions
    def write_subscription(query, _events)
      query.context.response_extensions["transport"] = "centrifugo"
    end
  end

  class Schema < GraphQL::Schema
    query(Query)
    subscription(Subscription)
    use(CentrifugoSubscriptions)
    use(GraphQL::Dataloader)
    complexity_cost_calculation_mode(:future)
    max_depth(6)
    max_complexity(50)
    max_query_string_tokens(2000)
  end
end
