require "bigdecimal"
require "json"
require "time"

# Daily mid-market reference rates and crypto prices, for display and estimates only.
# The rules are in docs/requirements.md (FR) and docs/requirements-moolkha-prices.md (PR).
module CurrencyRates
  # The provider of the currency rates requires this link on every page that shows them.
  # CoinGecko::ATTRIBUTION is the one for crypto prices.
  ATTRIBUTION = { text: "Rates By Exchange Rate API", url: "https://www.exchangerate-api.com" }.freeze
end

require_relative "currency_rates/version"
require_relative "currency_rates/errors"
require_relative "currency_rates/currencies"
require_relative "currency_rates/json_source"
require_relative "currency_rates/exchange_rate_api"
require_relative "currency_rates/memory_store"
require_relative "currency_rates/file_store"
require_relative "currency_rates/conversion"
require_relative "currency_rates/snapshot"
require_relative "currency_rates/client"
require_relative "currency_rates/coin_gecko"
require_relative "currency_rates/crypto_snapshot"
require_relative "currency_rates/crypto_client"
require_relative "currency_rates/market"
