# frozen_string_literal: true

source "https://rubygems.org"

ruby file: ".ruby-version"

gem "faraday", "~> 2.12"
gem "faraday-retry", "~> 2.2"
gem "mcp", "~> 1.13"
gem "puma", ">= 6.6"
gem "rails", "~> 8.1.4"

group :development, :test do
  gem "brakeman", require: false
  gem "bundler-audit", require: false
  gem "debug", platforms: %i[mri], require: "debug/prelude"
  gem "rspec-rails", "~> 8.0"
  gem "rubocop", require: false
  gem "rubocop-performance", require: false
  gem "rubocop-rails", require: false
  gem "rubocop-rspec", require: false
  gem "rubocop-rspec_rails", require: false
end

group :test do
  gem "simplecov", require: false
  gem "webmock", "~> 3.25"
end
