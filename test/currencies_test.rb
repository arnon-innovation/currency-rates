require "test_helper"

class CurrenciesTest < Minitest::Test
  include Helpers

  ALL = CurrencyRates::ISO_CURRENCIES

  def test_153_currencies_with_the_decimals_of_iso_4217
    assert_equal 153, ALL.size
    assert_equal({ 0 => 16, 2 => 129, 3 => 7, 4 => 1 }, ALL.values.tally.sort.to_h)
    assert_equal [0, 3, 4, 2, 2], ALL.values_at("KRW", "KWD", "CLF", "THB", "IDR")
    assert_empty %w[ANG BGN CNH FOK GGP HRK IMP JEP KID SLL TVD ZWL XDR] & ALL.keys
    assert_empty CurrencyRates::CURRENCIES.keys - ALL.keys
  end

  def test_the_default_is_still_the_11_currencies_of_version_0_2
    client = build_client
    assert_equal %w[CNY EUR GBP HKD IDR JPY MYR SGD THB USD VND], client.snapshot.currencies.keys.sort
    refresh_with(client, feed)
    assert_equal "18430877.0", client.convert("1000", from: "USD", to: "IDR").result.to_s("F")
    assert_raises(CurrencyRates::UnsupportedCurrency) { client.rate("USD", "KRW") }
  end

  def test_a_client_for_all_currencies
    now = T0 + HOUR
    client = CurrencyRates::Client.new(store: CurrencyRates::MemoryStore.new, currencies: ALL, clock: -> { now })
    source = client.instance_variable_get(:@source)
    body = JSON.generate(result: "success", base_code: "USD", time_last_update_unix: T0.to_i,
                         rates: { "USD" => 1, "KWD" => 0.30725, "KRW" => 1400.5, "IDR" => 18430.876768, "XDR" => 0.7 })
    source.define_singleton_method(:get) { |*, **| body }

    assert_equal 153 - 4, client.refresh.missing.size
    assert_equal "307.25", client.convert("1000", from: "USD", to: "KWD").result.to_s("F")
    assert_equal "0.307", client.convert("1", from: "USD", to: "KWD").result.to_s("F")
    assert_equal "18430876.77", client.convert("1000", from: "USD", to: "IDR").result.to_s("F")
    assert_unavailable(:missing, "THB") { client.rate("USD", "THB") }
    assert_raises(CurrencyRates::UnsupportedCurrency) { client.rate("USD", "XDR") }
  end

  def test_an_amount_too_small_to_show
    client = build_client
    refresh_with(client, feed)
    small = client.convert("0.1", from: "THB", to: "USD")
    assert small.below_minimum?
    assert_equal BigDecimal("0.01"), small.minimum
    refute client.convert("1", from: "THB", to: "USD").below_minimum?
    assert_equal BigDecimal(1), client.convert("1", from: "USD", to: "JPY").minimum
  end
end
