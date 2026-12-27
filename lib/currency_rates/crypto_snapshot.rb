module CurrencyRates
  # A coin as it may be shown now. Money is in the currency that was asked for.
  #
  # `status` is :ok, :delayed (shown, but the price is over 15 minutes old), or the reason why
  # `price`, `market_cap` and `change_24h` are nil: :stale, :missing or :held as in RateUnavailable,
  # or :no_currency_rate when the coin is fine but its price cannot be put in that currency.
  # `market_cap` and `change_24h` are also nil when the provider gave none. `change_24h` is the
  # change of the USD price in percent, whatever currency was asked for.
  Coin = Data.define(:id, :name, :symbol, :rank, :status, :price, :market_cap, :change_24h, :as_of) do
    def delayed? = status == :delayed
  end

  # The crypto prices of one round, in USD. Every coin has its own time.
  class CryptoSnapshot
    DELAYED_AFTER = 15 * 60
    MAX_AGE = 60 * 60

    def initialize(state, clock:)
      @entries = state && state["coins"]
      @clock = clock
    end

    # All coins, largest market cap first, also those whose price may not be shown.
    # Empty before the first fetch.
    def coins
      return [] unless @entries

      ids = @entries.keys.sort_by do |id|
        entry = @entries[id]
        [entry["market_cap"] ? -BigDecimal(entry["market_cap"]) : 0, entry["rank"] || Float::INFINITY, id]
      end
      ids.map { |id| coin(id) }
    end

    # Raises UnsupportedAsset for an id that is not in the list, or RateUnavailable before the first fetch.
    def coin(id)
      entry = entry(id)
      status = status(entry)
      shown = %i[ok delayed].include?(status)
      price, market_cap, change = entry.values_at("price", "market_cap", "change_24h").map { |v| BigDecimal(v) if v && shown }
      Coin.new(id: id, name: entry["name"], symbol: entry["symbol"], rank: entry["rank"], status: status,
               price: price, market_cap: market_cap, change_24h: change, as_of: time(entry))
    end

    # The price in USD. Raises UnsupportedAsset or RateUnavailable.
    def price(id)
      coin = coin(id)
      return coin.price if coin.price

      raise RateUnavailable.new(coin.status, "the price of #{id} cannot be shown (#{coin.status})", currency: id)
    end

    private

    def entry(id)
      raise RateUnavailable.new(:no_data, "no crypto prices have been fetched yet", currency: id) unless @entries

      @entries.fetch(id) do
        raise UnsupportedAsset, 'use a currency code such as "THB", or the id of a listed coin such as "bitcoin", not its symbol'
      end
    end

    def time(entry) = entry["as_of"] && Time.iso8601(entry["as_of"])

    def status(entry)
      return :missing unless entry["price"]

      age = @clock.call - time(entry)
      if age > MAX_AGE then :stale
      elsif entry["held"] then :held
      elsif age > DELAYED_AFTER then :delayed
      else :ok
      end
    end
  end
end
