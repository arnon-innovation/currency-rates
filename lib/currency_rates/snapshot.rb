module CurrencyRates
  # Units of `to` for 1 `from`, and the time the provider gave for it.
  Rate = Data.define(:from, :to, :value, :as_of)

  # The rates of one round. Use one snapshot for a whole page, so that every figure on it
  # comes from the same round.
  class Snapshot
    include Converter

    attr_reader :currencies

    def initialize(state, max_age:, clock:, currencies: CURRENCIES)
      @state = state || {}
      @max_age = max_age
      @clock = clock
      @currencies = currencies
    end

    # The provider's time for the rates, or nil before the first fetch.
    def as_of = @state["as_of"] && Time.iso8601(@state["as_of"])

    def stale? = !as_of.nil? && @clock.call - as_of > @max_age

    # The mid rate. Raises UnsupportedCurrency, SameCurrency or RateUnavailable.
    def rate(from, to)
      Rate.new(from: from, to: to, value: BigDecimal(ratio(from, to), RATE_DIGITS), as_of: as_of)
    end

    # Raises RateUnavailable when the rate may not be shown.
    def units_per_usd(code)
      raise RateUnavailable.new(:no_data, "no rates have been fetched yet") if as_of.nil?
      raise RateUnavailable.new(:stale, "the rates are too old to show") if stale?
      return BigDecimal(@state["rates"][code]) if @state["rates"].key?(code)

      if @state["held"].key?(code)
        raise RateUnavailable.new(:held, "the #{code} rate is waiting for a check", currency: code)
      end
      raise RateUnavailable.new(:missing, "the provider gave no #{code} rate", currency: code)
    end

    private

    def decimals(code) = @currencies.fetch(code)

    def ratio(from, to)
      [from, to].each do |code|
        raise UnsupportedCurrency, "use one of #{@currencies.keys.join(", ")}" unless @currencies.key?(code)
      end
      raise SameCurrency, "choose two different currencies" if from == to

      units_per_usd(to).to_r / units_per_usd(from).to_r
    end
  end
end
