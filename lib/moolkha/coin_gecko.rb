module Moolkha
  # CoinGecko's `/coins/markets`: the largest coins by market cap, priced in USD.
  # Terms: https://www.coingecko.com/en/api_terms
  class CoinGecko
    include JsonSource

    # CoinGecko asks for this link, to its API page, near the prices on every page that shows them.
    # See the license question on https://www.coingecko.com/en/api/pricing
    ATTRIBUTION = { text: "Data provided by CoinGecko", url: "https://www.coingecko.com/en/api" }.freeze

    # The key travels in a header, never in the address.
    PLANS = {
      demo: { url: "https://api.coingecko.com/api/v3", header: "x-cg-demo-api-key" },
      paid: { url: "https://pro-api.coingecko.com/api/v3", header: "x-cg-pro-api-key" }
    }.freeze
    PAGE_SIZE = 250

    # Money is in USD. `price` and `as_of` are both nil when the provider gave no usable price;
    # `rank`, `market_cap` and `change_24h` (percent) are nil when it gave none.
    Row = Data.define(:id, :name, :symbol, :rank, :price, :market_cap, :change_24h, :as_of)

    def initialize(api_key:, plan:, coins: 1000, url: nil, timeout: 5)
      raise ArgumentError, "api_key is empty or has spaces in it" unless api_key.is_a?(String) && api_key.match?(/\A[!-~]+\z/)
      raise ArgumentError, "plan must be one of #{PLANS.keys.join(", ")}" unless PLANS.key?(plan)
      raise ArgumentError, "coins must be an Integer above 0" unless coins.is_a?(Integer) && coins.positive?

      @url = url || PLANS[plan][:url]
      @headers = { PLANS[plan][:header] => api_key }
      @coins = coins
      @timeout = timeout
    end

    # One request for each page of 250 coins, no retry: a failed request counts against the quota too.
    # Raises SourceError when any page fails, so a round is complete or not used at all.
    def fetch
      size = [@coins, PAGE_SIZE].min
      rows = (1..@coins.ceildiv(size)).flat_map do |page|
        query = "vs_currency=usd&order=market_cap_desc&per_page=#{size}&page=#{page}"
        parse(get(URI("#{@url}/coins/markets?#{query}"), timeout: @timeout, headers: @headers))
      end
      # The ranking can move between two pages, so a coin can be on both.
      rows.uniq(&:id).first(@coins)
    end

    def parse(body)
      data = read_json(body)
      raise SourceError, "the provider's answer is not a list of coins" unless data.is_a?(Array) && data.all?(Hash)

      rows = data.filter_map { |coin| row(coin) }
      raise SourceError, "the provider's answer has no usable price" if rows.none?(&:price)

      rows
    end

    # Never shows the key.
    def inspect = "#<#{self.class} coins=#{@coins}>"

    private

    # An id that looks like a currency code is refused, so that a coin can never pass for a currency.
    def row(coin)
      id, name, symbol = coin.values_at("id", "name", "symbol")
      return unless [id, name, symbol].all? { |text| text.is_a?(String) && !text.empty? } && !id.match?(/\A[A-Z]{3}\z/)

      price = coin["current_price"]
      as_of = time(coin["last_updated"])
      price = as_of = nil unless usable?(price) && as_of
      Row.new(id: id, name: name, symbol: symbol.upcase, price: price && BigDecimal(price), as_of: as_of,
              rank: (coin["market_cap_rank"] if coin["market_cap_rank"].is_a?(Integer)),
              market_cap: (BigDecimal(coin["market_cap"]) if usable?(coin["market_cap"])), # it sends 0 for "unknown"
              change_24h: (BigDecimal(coin["price_change_percentage_24h"]) if number?(coin["price_change_percentage_24h"])))
    end

    def time(value)
      Time.iso8601(value).utc if value.is_a?(String)
    rescue ArgumentError
      nil
    end
  end
end
