require "bigdecimal"
require "json"
require "time"

# Daily mid-market reference rates and crypto prices, for display and estimates only.
# The rules are in docs/requirements.md (FR) and docs/requirements-moolkha-prices.md (PR).
module Moolkha
  # The provider of the currency rates requires this link on every page that shows them.
  # CoinGecko::ATTRIBUTION is the one for crypto prices.
  ATTRIBUTION = { text: "Rates By Exchange Rate API", url: "https://www.exchangerate-api.com" }.freeze
end

require_relative "moolkha/version"
require_relative "moolkha/errors"
require_relative "moolkha/currencies"
require_relative "moolkha/json_source"
require_relative "moolkha/exchange_rate_api"
require_relative "moolkha/memory_store"
require_relative "moolkha/file_store"
require_relative "moolkha/conversion"
require_relative "moolkha/snapshot"
require_relative "moolkha/client"
require_relative "moolkha/coin_gecko"
require_relative "moolkha/crypto_snapshot"
require_relative "moolkha/crypto_client"
require_relative "moolkha/market"
