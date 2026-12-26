require "bigdecimal"
require "json"
require "time"

# Daily mid-market reference rates, for display and estimates only.
# The rules (FR-2, FR-4, FR-5, FR-6) are in docs/requirements.md.
module CurrencyRates
  # Supported currencies, with the decimal places a converted amount is rounded to.
  CURRENCIES = {
    "THB" => 2, "USD" => 2, "EUR" => 2, "GBP" => 2, "SGD" => 2, "MYR" => 2,
    "IDR" => 0, "VND" => 0, "CNY" => 2, "HKD" => 2, "JPY" => 0
  }.freeze

  # The provider requires this link on every page that shows its rates.
  ATTRIBUTION = { text: "Rates By Exchange Rate API", url: "https://www.exchangerate-api.com" }.freeze
end

require_relative "currency_rates/version"
require_relative "currency_rates/errors"
require_relative "currency_rates/exchange_rate_api"
require_relative "currency_rates/memory_store"
require_relative "currency_rates/file_store"
require_relative "currency_rates/snapshot"
require_relative "currency_rates/client"
