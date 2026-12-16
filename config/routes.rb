# frozen_string_literal: true

get "health", to: "health#live"
get "health/live", to: "health#live"
get "health/ready", to: "health#ready"
if @examples_enabled
  get "examples", to: "examples#show"
  post "examples/validate", to: "examples#validate"
end
scope "/api" do
  namespace :v2 do
    resources :records, only: [:index, :create, :show, :update, :destroy], format: false do
      post "restore", on: :member
      delete "purge", on: :member
      post "bulk/create", on: :collection, action: :bulk_create
      post "bulk/delete", on: :collection, action: :bulk_delete
      post "bulk/upsert", on: :collection, action: :bulk_upsert
      post "bulk/update", on: :collection, action: :bulk_update
    end
  end
  namespace :v1 do
    get "realtime", to: "realtime#show"
    if @examples_enabled
      get "examples", to: "examples#index"
      post "examples/validate", to: "examples#validate"
    end
    resources :jobs, only: [:show, :create], format: false do
      get "events", on: :member
      post "cancel", on: :member
      post "retry", on: :member, action: :retry_job
    end
    resources :records, only: [:index, :create, :show, :update, :destroy], format: false do
      post "restore", on: :member
      delete "purge", on: :member
      post "bulk/create", on: :collection, action: :bulk_create
      post "bulk/delete", on: :collection, action: :bulk_delete
      post "bulk/upsert", on: :collection, action: :bulk_upsert
      post "bulk/update", on: :collection, action: :bulk_update
    end
    # Generated routes
  end
end
RackApi::Modules.new.files("routes.rb").each { |file| instance_eval(File.read(file), file) }
root to: "application#not_found"
match "*unmatched", to: "application#not_found", via: :all
