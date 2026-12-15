# frozen_string_literal: true

get "health", to: "health#live"
get "health/live", to: "health#live"
get "health/ready", to: "health#ready"
get "examples", to: "examples#show"
post "examples/validate", to: "examples#validate"
scope "/api" do
  namespace :v1 do
    get "examples", to: "examples#index"
    post "examples/validate", to: "examples#validate"
    resources :records, only: [:index, :create, :show, :update, :destroy], format: false do
      post "bulk/create", on: :collection, action: :bulk_create
      post "bulk/update", on: :collection, action: :bulk_update
    end
    # Generated routes
  end
end
root to: "application#not_found"
match "*unmatched", to: "application#not_found", via: :all
