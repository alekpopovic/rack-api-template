# frozen_string_literal: true

FactoryBot.define do
  factory :record_input, class: Hash do
    sequence(:external_id) { |index| "item_#{index}" }
    payload { { "available" => true } }
    initialize_with { attributes }
  end
end
