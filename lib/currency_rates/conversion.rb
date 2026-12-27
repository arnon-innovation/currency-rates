module CurrencyRates
  # An estimate: `result` is rounded to the decimal places of the target, and `minimum` is the
  # smallest amount those places can show.
  Conversion = Data.define(:amount, :result, :minimum, :rate) do
    # True when the result rounded to 0. Show "less than `minimum`", never 0.
    def below_minimum? = result.zero?
  end

  # Converts through USD with exact fractions. The class that includes it has `rate(from, to)`,
  # `ratio(from, to)` as a Rational, and `decimals(asset)`.
  module Converter
    AMOUNT = /\A\d+(\.\d+)?\z/
    RATE_DIGITS = 20

    # Rounds once, half to even.
    # `amount` is a String such as "1000.50", an Integer or a BigDecimal; a Float is refused.
    def convert(amount, from:, to:)
      amount = parse_amount(amount)
      rate = rate(from, to)
      scale = decimals(to)
      minor_units = (amount.to_r * ratio(from, to) * 10**scale).round(half: :even)
      Conversion.new(amount: amount, result: BigDecimal("#{minor_units}e-#{scale}"),
                     minimum: BigDecimal("1e-#{scale}"), rate: rate)
    end

    private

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
