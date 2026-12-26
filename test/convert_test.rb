require "test_helper"

class ConvertTest < Minitest::Test
  include Helpers

  def setup
    @client = build_client
    refresh_with(@client, feed)
  end

  def result(amount, from, to) = @client.convert(amount, from: from, to: to).result.to_s("F")

  def test_the_examples_in_the_requirements
    assert_equal "33938.96", result("1000", "USD", "THB")
    assert_equal "294.65", result("10000", "THB", "USD")
    assert_equal "3631.4", result("100", "EUR", "THB")
  end

  def test_currencies_without_decimals
    assert_equal "161894.0", result("1000", "USD", "JPY")
    assert_equal "18430877.0", result("1000", "USD", "IDR")
    assert_equal "25963438.0", result("1000", "USD", "VND")
  end

  def test_rounds_once_and_half_to_even
    refresh_with(@client, feed({ "THB" => "32" }))
    assert_equal "0.12", result("4", "THB", "USD")  # 0.125
    assert_equal "0.38", result("12", "THB", "USD") # 0.375
  end

  def test_table_and_calculator_use_the_same_rate
    conversion = @client.convert("1", from: "USD", to: "THB")
    assert_equal @client.rate("USD", "THB"), conversion.rate
    assert_equal BigDecimal("33.938962"), conversion.rate.value
    assert_equal T0, conversion.rate.as_of
  end

  def test_all_110_pairs_match_an_independent_calculation
    RATES.keys.permutation(2) do |from, to|
      exact = Rational("1234.56") * Rational(RATES[to]) / Rational(RATES[from])
      half_unit = Rational(1, 2 * 10**CurrencyRates::CURRENCIES[to])
      got = @client.convert("1234.56", from: from, to: to)
      assert_operator (got.result.to_r - exact).abs, :<=, half_unit, "#{from}->#{to}"
      assert_in_delta 1, got.rate.value.to_r * Rational(RATES[from]) / Rational(RATES[to]), 1e-15
    end
  end

  def test_accepts_integers_decimals_and_surrounding_spaces
    [1000, BigDecimal("1000"), " 1000.00 "].each { |amount| assert_equal "33938.96", result(amount, "USD", "THB") }
  end

  def test_refuses_an_amount_that_is_not_above_zero
    bad = [nil, "", " ", "0", "0.00", "-1", "abc", "1,000", "1e5", "1.", ".5", "1\n2", "NaN", "๑๐", 0, -5, 1.5,
           BigDecimal("NaN"), BigDecimal("Infinity"), BigDecimal("-1")]
    bad.each do |amount|
      assert_raises(CurrencyRates::InvalidAmount, amount.inspect) { result(amount, "USD", "THB") }
    end
  end

  def test_error_messages_do_not_repeat_the_amount
    error = assert_raises(CurrencyRates::InvalidAmount) { result("-98765", "USD", "THB") }
    refute_includes error.message, "98765"
  end

  def test_refuses_the_same_or_an_unknown_currency
    assert_raises(CurrencyRates::SameCurrency) { result("1", "THB", "THB") }
    ["KRW", "usd", "", nil].each do |code|
      assert_raises(CurrencyRates::UnsupportedCurrency) { result("1", code, "THB") }
      assert_raises(CurrencyRates::UnsupportedCurrency) { @client.rate("THB", code) }
    end
  end
end
