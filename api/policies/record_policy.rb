# frozen_string_literal: true

class RecordPolicy
  def initialize(claims, record)
    @claims = claims
    @record = record
  end

  def show?
    @claims["tenant_id"] == @record.fetch(:tenant_id) && @claims["scope"].to_s.split.include?("records:read")
  end
end
