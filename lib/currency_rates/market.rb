require "forwardable"

module CurrencyRates
  # Units of `to` for 1 `from`. Each side has its own time, because currencies and crypto come from
  # different rounds. USD is the base of all prices and has no time: its side is nil.
  MarketRate = Data.define(:from, :to, :value, :from_as_of, :to_as_of, :delayed) do
    # The older of the two times, or nil when neither side has one.
    def as_of = [from_as_of, to_as_of].compact.min

    # True when a coin on either side has a price over 15 minutes old.
    def delayed? = delayed
  end

  # Currencies and crypto together. A currency is its code, such as "THB"; a coin is the provider's
  # id, such as "bitcoin". Symbols are not accepted, because several coins share one.
  class Market
    extend Forwardable

    def_delegators :snapshot, :rate, :convert, :coins

    # `currencies` is a Client, `crypto` a CryptoClient.
    def initialize(currencies:, crypto:)
      @currencies = currencies
      @crypto = crypto
    end

    def snapshot = MarketSnapshot.new(currencies: @currencies.snapshot, crypto: @crypto.snapshot)
  end

  # Use one snapshot for a whole page, so that its table and calculator show the same prices.
  class MarketSnapshot
    include Converter

    COIN_DECIMALS = 8

    attr_reader :currencies, :crypto

    def initialize(currencies:, crypto:)
      @currencies = currencies
      @crypto = crypto
    end

    # Raises UnsupportedAsset, SameCurrency or RateUnavailable.
    def rate(from, to)
      value = BigDecimal(ratio(from, to), RATE_DIGITS)
      MarketRate.new(from: from, to: to, value: value, from_as_of: as_of(from), to_as_of: as_of(to),
                     delayed: [from, to].any? { |asset| !currency?(asset) && @crypto.coin(asset).delayed? })
    end

    # All coins with money in `currency`, largest market cap first. `price` is the value of
    # `rate(coin.id, currency)`: our USD price times our rate, not the provider's own price in it.
    def coins(currency)
      raise UnsupportedAsset, "use a currency code, such as \"THB\"" unless currency?(currency)

      units = begin
        units_per_usd(currency)
      rescue RateUnavailable
        nil
      end
      @crypto.coins.map { |coin| in_currency(coin, units) }
    end

    private

    def in_currency(coin, units)
      return coin if coin.price.nil?
      return coin.with(status: :no_currency_rate, price: nil, market_cap: nil, change_24h: nil) if units.nil?

      coin.with(price: BigDecimal(coin.price.to_r * units.to_r, RATE_DIGITS),
                market_cap: coin.market_cap && BigDecimal(coin.market_cap.to_r * units.to_r, RATE_DIGITS))
    end

    def ratio(from, to)
      [from, to].each { |asset| currency?(asset) || @crypto.coin(asset) }
      raise SameCurrency, "choose two different currencies or coins" if from == to

      usd_price(from) / usd_price(to)
    end

    def usd_price(asset) = currency?(asset) ? 1 / units_per_usd(asset).to_r : @crypto.price(asset).to_r

    # Crypto prices are in USD, so USD needs no currency rate and works when those are not available.
    def units_per_usd(code) = code == "USD" ? BigDecimal(1) : @currencies.units_per_usd(code)

    def as_of(asset)
      return @crypto.coin(asset).as_of unless currency?(asset)

      @currencies.as_of unless asset == "USD"
    end

    def currency?(asset) = @currencies.currencies.key?(asset)

    def decimals(asset) = currency?(asset) ? @currencies.currencies.fetch(asset) : COIN_DECIMALS
  end
end
