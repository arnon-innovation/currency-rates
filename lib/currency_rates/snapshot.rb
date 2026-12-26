module CurrencyRates
  # Units of `to` for 1 `from`, and the time the provider gave for it.
  Rate = Data.define(:from, :to, :value, :as_of)

  # An estimate: `result` is rounded to the decimal places of `to`.
  Conversion = Data.define(:amount, :result, :rate)

  # The rates of one round. Use one snapshot for a whole page, so that every figure on it
  # comes from the same round.
  class Snapshot
    AMOUNT = /\A\d+(\.\d+)?\z/
    RATE_DIGITS = 20

    def initialize(state, max_age:, clock:)
      @state = state || {}
      @max_age = max_age
      @clock = clock
    end

    # The provider's time for the rates, or nil before the first fetch.
    def as_of = @state["as_of"] && Time.iso8601(@state["as_of"])

    def stale? = !as_of.nil? && @clock.call - as_of > @max_age

    # The mid rate. Raises UnsupportedCurrency, SameCurrency or RateUnavailable.
    def rate(from, to)
      Rate.new(from: from, to: to, value: BigDecimal(ratio(from, to), RATE_DIGITS), as_of: as_of)
    end

    # Converts through USD with exact fractions and rounds once, half to even.
    # `amount` is a String such as "1000.50", an Integer or a BigDecimal; a Float is refused.
    def convert(amount, from:, to:)
      amount = parse_amount(amount)
      rate = rate(from, to)
      scale = CURRENCIES.fetch(to)
      minor_units = (amount.to_r * ratio(from, to) * 10**scale).round(half: :even)
      Conversion.new(amount: amount, result: BigDecimal("#{minor_units}e-#{scale}"), rate: rate)
    end

    private

    def ratio(from, to)
      [from, to].each do |code|
        raise UnsupportedCurrency, "use one of #{CURRENCIES.keys.join(", ")}" unless CURRENCIES.key?(code)
      end
      raise SameCurrency, "choose two different currencies" if from == to

      units_per_usd(to).to_r / units_per_usd(from).to_r
    end

    def units_per_usd(code)
      raise RateUnavailable.new(:no_data, "no rates have been fetched yet") if as_of.nil?
      raise RateUnavailable.new(:stale, "the rates are too old to show") if stale?
      return BigDecimal(@state["rates"][code]) if @state["rates"].key?(code)

      if @state["held"].key?(code)
        raise RateUnavailable.new(:held, "the #{code} rate is waiting for a check", currency: code)
      end
      raise RateUnavailable.new(:missing, "the provider gave no #{code} rate", currency: code)
    end

    def parse_amount(value)
      amount = case value
               when Integer, BigDecimal then BigDecimal(value)
               when String then BigDecimal(value.strip) if value.strip.match?(AMOUNT)
               end
      return amount if amount&.finite? && amount.positive?

      raise InvalidAmount, 'enter an amount above 0 using digits and a decimal point, such as "1000.50"'
    end
  end
end
