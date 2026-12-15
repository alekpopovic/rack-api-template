# frozen_string_literal: true

source "https://rubygems.org"

ruby file: ".ruby-version"

gem "zeitwerk"
gem "rake"
gem "rackup"
gem "rack-cors"
gem "rack-session"
gem "cgi"
gem "actionpack"
gem "puma", "~> 8.0.4"
gem "dry-validation"
gem "sidekiq"
# Sidekiq 8.0.3 uses the positional timeout API removed in connection_pool 3.
gem "connection_pool", "~> 2.5"
gem "sidekiq-scheduler"

group :development do
  gem "foreman"
  gem "rb-fsevent"
  gem "rerun"
  gem "dotenv"
  gem "stackprof", require: false
end

group :development, :test do
  gem "debug", platforms: [:mri, :windows]
  gem "faker"
  gem "rubocop-shopify", require: false
  gem "bundler-audit", require: false
end

group :test do
  gem "factory_bot"
  gem "rspec"
  gem "rack-test"
  gem "simplecov", require: false
  gem "json_schemer", require: false
end

group :integrations, optional: true do
  gem "sequel"
  gem "pg"
  gem "jwt"
  gem "pundit"
  gem "aws-sdk-s3"
  gem "nats-pure", require: false
  gem "stripe", require: false
  gem "csv"
  gem "redis-cluster-client", require: false
  gem "mail"
  gem "faraday"
  gem "flipper"
  gem "sentry-ruby"
  gem "opentelemetry-sdk"
  gem "opentelemetry-exporter-otlp"
end

group :mutation, optional: true do
  gem "mutant-rspec", "~> 0.17.1", require: false
end

group :typing, optional: true do
  gem "steep", require: false
end
