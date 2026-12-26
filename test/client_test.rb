require "test_helper"

class ClientTest < Minitest::Test
  include Helpers

  def setup
    @client = build_client
  end

  def test_no_data_before_the_first_fetch
    assert_unavailable(:no_data) { @client.rate("USD", "THB") }
    assert_nil @client.as_of
    refute @client.stale?
    assert_empty @client.held
  end

  def test_reading_never_calls_the_provider
    refresh_with(@client, feed)
    20.times { @client.convert("1", from: "USD", to: "THB") }
    assert_equal 1, @source.calls
  end

  def test_only_the_missing_currency_is_hidden
    refresh_with(@client, feed)
    result = refresh_with(@client, feed(as_of: T0 + 24 * HOUR, without: ["MYR"]).tap { @now += 24 * HOUR })
    assert result.ok?
    assert_equal ["MYR"], result.missing
    assert_unavailable(:missing, "MYR") { @client.rate("USD", "MYR") }
    assert @client.rate("USD", "THB")
  end

  def test_a_failed_fetch_keeps_the_last_rates_and_their_time
    refresh_with(@client, feed)
    @now += 24 * HOUR
    result = refresh_with(@client, CurrencyRates::SourceError.new("down"))
    refute result.ok?
    assert_equal "down", result.error.message
    assert_equal T0, @client.rate("USD", "THB").as_of
    assert_empty @alerts
  end

  def test_a_failed_first_fetch
    refute refresh_with(@client, CurrencyRates::SourceError.new("down")).ok?
    assert_unavailable(:no_data) { @client.rate("USD", "THB") }
  end

  def test_rates_stop_showing_after_48_hours
    refresh_with(@client, feed)
    @now = T0 + 48 * HOUR
    assert @client.rate("USD", "THB")
    @now += 1
    assert_unavailable(:stale) { @client.rate("USD", "THB") }
  end

  def test_a_snapshot_that_is_kept_also_becomes_stale
    refresh_with(@client, feed)
    snapshot = @client.snapshot
    @now = T0 + 49 * HOUR
    assert_unavailable(:stale) { snapshot.rate("USD", "THB") }
  end

  def test_stale_alert_is_sent_once_and_again_after_a_recovery
    refresh_with(@client, feed)
    @now = T0 + 49 * HOUR
    2.times { refresh_with(@client, CurrencyRates::SourceError.new("down")) }
    assert_equal [[:rates_stale, { as_of: T0 }]], @alerts

    refresh_with(@client, feed(as_of: @now))
    assert @client.rate("USD", "THB")
    @now += 49 * HOUR
    refresh_with(@client, CurrencyRates::SourceError.new("down"))
    assert_equal 2, @alerts.size
  end

  def test_a_provider_stuck_on_old_rates_is_stale_too
    refresh_with(@client, feed)
    @now = T0 + 49 * HOUR
    assert refresh_with(@client, feed).ok?
    assert_unavailable(:stale) { @client.rate("USD", "THB") }
    assert_equal [:rates_stale], @alerts.map(&:first)
  end

  def test_an_older_or_future_answer_is_refused
    refresh_with(@client, feed)
    refute refresh_with(@client, feed({ "THB" => "34" }, as_of: T0 - 1)).ok?
    refute refresh_with(@client, feed({ "THB" => "34" }, as_of: @now + 2 * HOUR)).ok?
    assert_equal BigDecimal("33.938962"), @client.rate("USD", "THB").value
  end

  def test_a_change_of_exactly_ten_percent_is_accepted_and_more_is_held
    refresh_with(@client, feed({ "THB" => "30", "EUR" => "1", "CNY" => "10" }))
    refresh_with(@client, feed({ "THB" => "33", "EUR" => "1.100001", "CNY" => "8.99" }))
    assert_equal BigDecimal("33"), @client.rate("USD", "THB").value
    assert_equal %w[CNY EUR], @client.held.map(&:currency).sort
    assert_unavailable(:held, "EUR") { @client.rate("USD", "EUR") }
    assert_unavailable(:held, "CNY") { @client.convert("1", from: "CNY", to: "THB") }
  end

  def test_held_rate_details_and_a_single_alert
    refresh_with(@client, feed({ "THB" => "30" }))
    result = refresh_with(@client, feed({ "THB" => "36" }))
    refresh_with(@client, feed({ "THB" => "36" }))
    held = CurrencyRates::HeldRate.new(currency: "THB", units_per_usd: BigDecimal("36"), previous: BigDecimal("30"), as_of: T0)
    assert_equal [held], result.held
    assert_equal BigDecimal("20"), held.change_percent
    assert_equal [[:rates_held, { rates: [held] }]], @alerts
  end

  def test_approving_releases_the_rate_and_makes_it_the_new_base
    refresh_with(@client, feed({ "THB" => "30" }))
    refresh_with(@client, feed({ "THB" => "36" }))
    @client.approve("THB", units_per_usd: "36.0")
    assert_equal BigDecimal("36"), @client.rate("USD", "THB").value
    assert_empty @client.held

    refresh_with(@client, feed({ "THB" => "37" }))
    assert_equal BigDecimal("37"), @client.rate("USD", "THB").value
  end

  def test_only_the_value_that_was_checked_can_be_approved
    refresh_with(@client, feed({ "THB" => "30" }))
    refresh_with(@client, feed({ "THB" => "36" }))
    refresh_with(@client, feed({ "THB" => "90" }))
    assert_raises(CurrencyRates::NotHeld) { @client.approve("THB", units_per_usd: "36") }
    assert_raises(CurrencyRates::NotHeld) { @client.approve("EUR", units_per_usd: "0.934596") }
    assert_unavailable(:held, "THB") { @client.rate("USD", "THB") }
  end

  def test_a_held_rate_that_comes_back_is_shown_again_and_can_alert_again
    refresh_with(@client, feed({ "THB" => "30" }))
    refresh_with(@client, feed({ "THB" => "36" }))
    refresh_with(@client, feed({ "THB" => "31" }))
    assert_equal BigDecimal("31"), @client.rate("USD", "THB").value
    refresh_with(@client, feed({ "THB" => "36" }))
    assert_equal 2, @alerts.size
  end

  def test_a_jump_is_still_noticed_after_the_currency_was_missing
    refresh_with(@client, feed({ "THB" => "30" }))
    refresh_with(@client, feed(without: ["THB"]))
    refresh_with(@client, feed({ "THB" => "36" }))
    assert_unavailable(:held, "THB") { @client.rate("USD", "THB") }
  end

  def test_an_alert_that_fails_is_sent_again_and_the_rates_are_kept
    refresh_with(@client, feed({ "THB" => "30" }))
    failing = CurrencyRates::Client.new(store: @client.instance_variable_get(:@store), source: @source,
                                        clock: -> { @now }, on_alert: ->(*) { raise "mail server down" })
    @source.push(feed({ "THB" => "36", "EUR" => "0.95" }))
    assert_raises(RuntimeError) { failing.refresh }
    assert_equal BigDecimal("0.95"), @client.rate("USD", "EUR").value
    refresh_with(@client, feed({ "THB" => "36" }))
    assert_equal [:rates_held], @alerts.map(&:first)
  end

  def test_without_an_alert_handler_a_warning_is_printed
    @now = T0
    client = CurrencyRates::Client.new(store: CurrencyRates::MemoryStore.new, source: @source, clock: -> { @now })
    refresh_with(client, feed({ "THB" => "30" }))
    _, err = capture_io { refresh_with(client, feed({ "THB" => "36" })) }
    assert_includes err, "rates_held"
  end
end
