require "test_helper"

class MarketTest < Minitest::Test
  include Helpers

  def setup
    @currencies = build_client
    @crypto = build_crypto
    @market = CurrencyRates::Market.new(currencies: @currencies, crypto: @crypto)
  end

  def fetch_both
    refresh_with(@currencies, feed)
    refresh_crypto(@crypto, round)
  end

  def result(amount, from, to) = @market.convert(amount, from: from, to: to).result.to_s("F")

  def test_the_examples_in_the_requirements
    fetch_both
    assert_equal "1676991.99", result("1", "bitcoin", "THB")
    assert_equal "0.00059631", result("1000", "THB", "bitcoin")
    assert_equal "23090.13", result("0.5", "bitcoin", "EUR")
  end

  def test_currencies_give_the_same_figures_as_the_client
    fetch_both
    RATES.keys.permutation(2) do |from, to|
      assert_equal @currencies.convert("1234.56", from: from, to: to).result, @market.convert("1234.56", from: from, to: to).result
      assert_equal @currencies.rate(from, to).value, @market.rate(from, to).value
    end
  end

  def test_every_pair_matches_an_independent_calculation
    fetch_both
    usd = RATES.transform_values { |v| 1 / Rational(v) }.merge(COINS.transform_values { |v| Rational(v[2]) })
    usd.keys.permutation(2) do |from, to|
      places = CurrencyRates::CURRENCIES.fetch(to, 8)
      exact = Rational("1234.56") * usd[from] / usd[to]
      got = @market.convert("1234.56", from: from, to: to)
      assert_operator (got.result.to_r - exact).abs, :<=, Rational(1, 2 * 10**places), "#{from}->#{to}"
    end
  end

  def test_the_table_and_the_calculator_agree
    fetch_both
    snapshot = @market.snapshot
    %w[THB EUR USD].each do |currency|
      coins = snapshot.coins(currency)
      assert_equal COINS.keys, coins.map(&:id)
      coins.each { |coin| assert_equal snapshot.rate(coin.id, currency).value, coin.price, "#{coin.id} #{currency}" }
    end
    bitcoin = snapshot.coins("THB").first
    assert_equal BigDecimal("999000") * BigDecimal("33.938962"), bitcoin.market_cap
    assert_equal BigDecimal("1.5"), bitcoin.change_24h
  end

  def test_each_side_has_its_own_time
    fetch_both
    rate = @market.rate("bitcoin", "THB")
    assert_equal [@now - 60, T0, T0], [rate.from_as_of, rate.to_as_of, rate.as_of]
    assert_equal [T0, @now - 60], [@market.rate("THB", "bitcoin").from_as_of, @market.rate("THB", "bitcoin").to_as_of]
    assert_equal [@now - 60, nil, @now - 60], [@market.rate("bitcoin", "USD").from_as_of, @market.rate("bitcoin", "USD").to_as_of, @market.rate("bitcoin", "USD").as_of]
  end

  def test_a_delayed_coin_marks_the_rate_on_either_side
    fetch_both
    refute @market.rate("bitcoin", "THB").delayed?
    @now += 20 * 60
    assert @market.rate("bitcoin", "THB").delayed?
    assert @market.convert("1", from: "THB", to: "bitcoin").rate.delayed?
    refute @market.rate("USD", "THB").delayed?
  end

  def test_an_amount_too_small_to_show
    fetch_both
    small = @market.convert("0.0001", from: "THB", to: "bitcoin")
    assert small.below_minimum?
    assert_equal BigDecimal("0.00000001"), small.minimum
    assert @market.convert("1", from: "tiny", to: "THB").below_minimum?
  end

  def test_crypto_works_in_usd_when_the_currency_rates_do_not
    refresh_crypto(@crypto, round)
    assert_equal BigDecimal("49412"), @market.rate("bitcoin", "USD").value
    assert @market.rate("bitcoin", "ethereum")
    assert_unavailable(:no_data) { @market.rate("bitcoin", "THB") }
    assert_equal :ok, @market.coins("USD").first.status
  end

  def test_prices_in_baht_are_hidden_when_the_baht_rate_cannot_be_used
    fetch_both
    @now = T0 + 49 * HOUR
    refresh_crypto(@crypto, round)
    assert_unavailable(:stale) { @market.rate("bitcoin", "THB") }
    coin = @market.coins("THB").first
    assert_equal ["Bitcoin", :no_currency_rate, nil, nil, nil], [coin.name, coin.status, coin.price, coin.market_cap, coin.change_24h]
  end

  def test_a_held_baht_rate_hides_only_prices_in_baht
    fetch_both
    refresh_with(@currencies, feed({ "THB" => "40" }))
    assert_unavailable(:held, "THB") { @market.convert("1", from: "bitcoin", to: "THB") }
    assert @market.rate("bitcoin", "EUR")
  end

  def test_currencies_work_when_crypto_does_not
    refresh_with(@currencies, feed)
    assert_equal "33938.96", result("1000", "USD", "THB")
    assert_empty @market.coins("THB")
    assert_unavailable(:no_data, "bitcoin") { @market.rate("bitcoin", "THB") }
  end

  def test_a_coin_with_the_symbol_of_a_currency_is_not_that_currency
    refresh_with(@currencies, feed)
    refresh_crypto(@crypto, [coin("mantle"), coin("bitcoin")])
    assert_equal "MNT", @market.coins("USD").find { |coin| coin.id == "mantle" }.symbol
    assert_raises(CurrencyRates::UnsupportedAsset) { @market.rate("MNT", "THB") }
    assert_equal BigDecimal("0.61"), @market.rate("mantle", "USD").value
  end

  def test_wrong_input
    fetch_both
    assert_raises(CurrencyRates::SameCurrency) { result("1", "bitcoin", "bitcoin") }
    assert_raises(CurrencyRates::SameCurrency) { result("1", "THB", "THB") }
    ["BTC", "btc", "KRW", "", nil].each { |asset| assert_raises(CurrencyRates::UnsupportedAsset) { result("1", asset, "THB") } }
    ["bitcoin", "KRW", nil].each { |currency| assert_raises(CurrencyRates::UnsupportedAsset) { @market.coins(currency) } }
    ["", "0", "-1", "abc", 1.5, nil].each { |amount| assert_raises(CurrencyRates::InvalidAmount) { result(amount, "bitcoin", "THB") } }
  end
end
