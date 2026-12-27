require "test_helper"

class CryptoClientTest < Minitest::Test
  include Helpers

  MINUTE = 60

  def setup
    @client = build_crypto
  end

  def coin_now(id) = @client.snapshot.coin(id)
  def down = CurrencyRates::SourceError.new("down")

  # Moves on 5 minutes and refreshes with these prices.
  def next_round(prices = {}, **options)
    @now += 5 * MINUTE
    refresh_crypto(@client, round(prices, **options))
  end

  def test_no_data_before_the_first_fetch
    assert_empty @client.snapshot.coins
    assert_empty @client.held
    assert_unavailable(:no_data, "bitcoin") { @client.snapshot.price("bitcoin") }
    refute refresh_crypto(@client, down).ok?
    assert_empty @crypto_alerts
  end

  def test_reading_never_calls_the_provider
    result = refresh_crypto(@client, round)
    assert_equal [true, 4, []], [result.ok?, result.coins, result.held]
    20.times { @client.snapshot.price("bitcoin") }
    assert_equal 1, @crypto_source.calls
  end

  def test_coins_are_known_by_id_only
    refresh_crypto(@client, round)
    assert_equal BigDecimal("49412"), @client.snapshot.price("bitcoin")
    ["btc", "BTC", "Bitcoin", "", nil].each do |id|
      assert_raises(CurrencyRates::UnsupportedAsset) { @client.snapshot.price(id) }
    end
  end

  def test_coins_are_sorted_by_market_cap_with_unknown_ones_last
    small = coin("bitcoin", market_cap: "5")
    unknown = coin("mantle").with(market_cap: nil, rank: nil)
    refresh_crypto(@client, [unknown, small, coin("ethereum", market_cap: "10")])
    assert_equal %w[ethereum bitcoin mantle], @client.snapshot.coins.map(&:id)
    assert_nil coin_now("mantle").market_cap
  end

  def test_the_age_of_each_coin_counts_not_the_time_of_the_fetch
    refresh_crypto(@client, [coin("bitcoin", as_of: @now), coin("ethereum", as_of: @now - 15 * MINUTE),
                             coin("mantle", as_of: @now - 15 * MINUTE - 1), coin("tiny", as_of: @now - 60 * MINUTE - 1)])
    assert_equal %i[ok ok delayed stale], @client.snapshot.coins.map(&:status)
    assert coin_now("mantle").delayed?
    assert_equal BigDecimal("0.61"), @client.snapshot.price("mantle")
    assert_equal [nil, nil, nil], [coin_now("tiny").price, coin_now("tiny").market_cap, coin_now("tiny").change_24h]
    assert_unavailable(:stale, "tiny") { @client.snapshot.price("tiny") }
  end

  def test_a_price_is_shown_until_exactly_60_minutes
    refresh_crypto(@client, [coin("bitcoin", as_of: @now)])
    snapshot = @client.snapshot
    @now += 60 * MINUTE
    assert_equal :delayed, snapshot.coin("bitcoin").status
    @now += 1
    assert_unavailable(:stale, "bitcoin") { snapshot.price("bitcoin") }
  end

  def test_a_failed_round_keeps_the_last_prices_and_their_time
    refresh_crypto(@client, round)
    time = coin_now("bitcoin").as_of
    @now += 5 * MINUTE
    result = refresh_crypto(@client, down)
    assert_equal [false, "down", 0], [result.ok?, result.error.message, result.coins]
    assert_equal [BigDecimal("49412"), time], [coin_now("bitcoin").price, coin_now("bitcoin").as_of]
  end

  def test_an_older_answer_does_not_replace_a_newer_price
    refresh_crypto(@client, round)
    refresh_crypto(@client, round({ "bitcoin" => "49000" }, as_of: @now - 120))
    refresh_crypto(@client, round({ "bitcoin" => "49000" }))
    assert_equal BigDecimal("49412"), coin_now("bitcoin").price
  end

  def test_a_time_in_the_future_is_not_used
    late = @now + 5 * MINUTE + 1
    refresh_crypto(@client, [coin("bitcoin"), coin("ethereum", as_of: late), coin("mantle", as_of: late - 1)])
    assert_equal %i[ok missing ok], %w[bitcoin ethereum mantle].map { |id| coin_now(id).status }
    refute refresh_crypto(@client, [coin("bitcoin", as_of: late)]).ok?
  end

  def test_a_coin_without_a_price_is_listed_as_missing_until_it_has_one
    refresh_crypto(@client, round({ "mantle" => nil }))
    assert_equal ["Mantle", :missing, nil], [coin_now("mantle").name, coin_now("mantle").status, coin_now("mantle").as_of]
    assert_unavailable(:missing, "mantle") { @client.snapshot.price("mantle") }
    next_round
    assert_equal :ok, coin_now("mantle").status
    next_round({ "mantle" => nil })
    assert_equal BigDecimal("0.61"), coin_now("mantle").price # the last real price, with its own time
    assert_equal :ok, coin_now("mantle").status
  end

  def test_a_coin_that_drops_out_of_the_list_stays_until_its_price_is_too_old
    refresh_crypto(@client, round)
    next_round(without: ["mantle"])
    assert_equal BigDecimal("0.61"), coin_now("mantle").price
    11.times { next_round(without: ["mantle"]) }
    assert_raises(CurrencyRates::UnsupportedAsset) { coin_now("mantle") }

    next_round({ "mantle" => "1.61" })
    assert_equal :held, coin_now("mantle").status # still compared with its last accepted price
  end

  def test_a_change_of_exactly_20_percent_is_accepted_and_more_is_hidden
    refresh_crypto(@client, round({ "bitcoin" => "100", "ethereum" => "100", "mantle" => "100" }))
    next_round({ "bitcoin" => "120", "ethereum" => "120.001", "mantle" => "79.999" })
    assert_equal BigDecimal("120"), coin_now("bitcoin").price
    assert_equal %w[ethereum mantle], @client.held.map(&:id)
    assert_unavailable(:held, "ethereum") { @client.snapshot.price("ethereum") }
    assert_equal [nil, nil, nil], [coin_now("mantle").price, coin_now("mantle").market_cap, coin_now("mantle").change_24h]
  end

  def test_three_steady_prices_are_accepted_and_become_the_new_base
    refresh_crypto(@client, round({ "bitcoin" => "100" }))
    next_round({ "bitcoin" => "200" })
    held = @client.held.first
    assert_equal ["bitcoin", "Bitcoin", 200, 100, @now, 100], [held.id, held.name, held.price, held.previous, held.since, held.change_percent]
    next_round({ "bitcoin" => "210" })
    assert_equal :held, coin_now("bitcoin").status
    next_round({ "bitcoin" => "205" })
    assert_equal BigDecimal("205"), coin_now("bitcoin").price
    next_round({ "bitcoin" => "240" })
    assert_equal BigDecimal("240"), coin_now("bitcoin").price
    assert_empty @client.held
  end

  def test_only_the_last_three_prices_count_and_they_must_be_within_5_percent
    refresh_crypto(@client, round({ "bitcoin" => "100" }))
    %w[200 210.01 200 210.02].each do |price|
      next_round({ "bitcoin" => price })
      assert_equal :held, coin_now("bitcoin").status, price
    end
    next_round({ "bitcoin" => "206" })
    assert_equal :held, coin_now("bitcoin").status # 200, 210.02, 206
    next_round({ "bitcoin" => "208" })
    assert_equal BigDecimal("208"), coin_now("bitcoin").price
  end

  def test_a_price_that_comes_back_is_shown_at_once_and_the_count_starts_again
    refresh_crypto(@client, round({ "bitcoin" => "100" }))
    2.times { next_round({ "bitcoin" => "200" }) }
    next_round({ "bitcoin" => "101" })
    assert_equal BigDecimal("101"), coin_now("bitcoin").price
    2.times { next_round({ "bitcoin" => "200" }) }
    assert_equal :held, coin_now("bitcoin").status
  end

  def test_one_wrong_price_that_is_repeated_is_not_three_rounds
    refresh_crypto(@client, round({ "bitcoin" => "100" }))
    same_time = @now + 4 * MINUTE + Rational(1234, 10_000)
    6.times { next_round({ "bitcoin" => "200" }, as_of: same_time) }
    assert_equal :held, coin_now("bitcoin").status
  end

  def test_unsettled_alert_after_60_minutes_and_only_once
    refresh_crypto(@client, round({ "bitcoin" => "100" }))
    prices = %w[200 300].cycle
    12.times { next_round({ "bitcoin" => prices.next }) }
    unsettled = @crypto_alerts.select { |event, _| event == :crypto_unsettled }
    assert_empty unsettled # 55 minutes
    next_round({ "bitcoin" => prices.next }) # exactly 60
    assert_equal :crypto_unsettled, @crypto_alerts.last&.first
    2.times { next_round({ "bitcoin" => prices.next }) }
    unsettled = @crypto_alerts.select { |event, _| event == :crypto_unsettled }
    assert_equal [["bitcoin"]], unsettled.map { |_, details| details[:coins].map(&:id) }
  end

  def many(hidden, total, as_of: @now - 60)
    Array.new(total) { |n| coin("coin-#{n}", price: "1", as_of: n < hidden ? @now - 2 * HOUR : as_of) }
  end

  def test_alert_when_over_10_percent_is_hidden_but_not_for_single_coins
    refresh_crypto(@client, many(2, 20))
    assert_empty @crypto_alerts
    refresh_crypto(build = build_crypto, many(3, 20))
    2.times { refresh_crypto(build, many(3, 20)) }
    assert_equal [[:crypto_hidden, { hidden: 3, total: 20 }]], @crypto_alerts
  end

  def test_the_hidden_alert_can_be_sent_again_after_a_recovery
    refresh_crypto(@client, many(3, 20))
    refresh_crypto(@client, many(0, 20))
    @now += 2 * HOUR
    refresh_crypto(@client, many(0, 17))
    assert_equal 1, @crypto_alerts.size # the other three left the list
    refresh_crypto(@client, Array.new(20) { |n| coin("coin-#{n}", price: n >= 17 ? nil : "1") })
    assert_equal 2, @crypto_alerts.size
  end

  def test_an_outage_alerts_once_after_60_minutes_and_not_twice_for_old_prices
    refresh_crypto(@client, round)
    fetched_at = @now
    12.times { @now += 5 * MINUTE; refresh_crypto(@client, down) }
    assert_empty @crypto_alerts
    3.times { @now += 5 * MINUTE; refresh_crypto(@client, down) }
    assert_equal [[:crypto_stale, { fetched_at: fetched_at }]], @crypto_alerts

    next_round
    13.times { @now += 5 * MINUTE; refresh_crypto(@client, down) }
    assert_equal 2, @crypto_alerts.size
  end

  def test_an_alert_that_fails_is_sent_again_and_the_prices_are_kept
    store = CurrencyRates::MemoryStore.new
    client = build_crypto(store: store)
    failing = CurrencyRates::CryptoClient.new(store: store, source: @crypto_source, clock: -> { @now }, on_alert: ->(*) { raise "mail server down" })
    @crypto_source.push(many(3, 20))
    assert_raises(RuntimeError) { failing.refresh }
    assert_equal BigDecimal(1), client.snapshot.price("coin-9")
    refresh_crypto(client, many(3, 20))
    assert_equal [:crypto_hidden], @crypto_alerts.map(&:first)
  end

  def test_the_state_survives_in_a_file
    Dir.mktmpdir do |dir|
      path = File.join(dir, "crypto.json")
      client = build_crypto(store: CurrencyRates::FileStore.new(path))
      refresh_crypto(client, round({ "bitcoin" => "100" }))
      @now += 5 * MINUTE
      refresh_crypto(client, round({ "bitcoin" => "200" }))
      again = CurrencyRates::CryptoClient.new(store: CurrencyRates::FileStore.new(path), source: nil, clock: -> { @now })
      assert_equal client.snapshot.coins, again.snapshot.coins
      assert_equal client.held, again.held
      assert_equal BigDecimal("0.000000000221818"), again.snapshot.price("tiny")
    end
  end

  def test_the_store_of_the_currency_rates_is_refused_and_left_alone
    store = CurrencyRates::MemoryStore.new
    refresh_with(build_client(store: store), feed)
    before = store.read
    client = build_crypto(store: store)
    assert_raises(CurrencyRates::StoreError) { client.snapshot }
    assert_raises(CurrencyRates::StoreError) { refresh_crypto(client, round) }
    assert_same before, store.read
  end
end
