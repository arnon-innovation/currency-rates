require "test_helper"
require "pp"
require "socket"

class CoinGeckoTest < Minitest::Test
  include Helpers

  KEY = "CG-not-a-real-key"
  ROW = { id: "bitcoin", symbol: "btc", name: "Bitcoin", current_price: 49412, market_cap: 994378770685,
          market_cap_rank: 1, price_change_percentage_24h: 0.05488, last_updated: "2026-12-26T00:58:44.123Z" }.freeze

  def source(**options) = Moolkha::CoinGecko.new(api_key: KEY, plan: :demo, **options)
  def parse(data) = source.parse(data.is_a?(String) ? data : JSON.generate(data))
  def rows(count, from: 0) = Array.new(count) { |n| ROW.merge(id: "coin-#{from + n}", market_cap_rank: from + n + 1) }

  # Serves the answers in order on this machine and returns [result or error, requests].
  def serve(answers, **options)
    server = TCPServer.new("127.0.0.1", 0)
    requests = []
    thread = Thread.new do
      answers.each do |status, body|
        socket = server.accept
        head = +""
        while (line = socket.gets) && line != "\r\n"; head << line; end
        requests << head
        socket.write("HTTP/1.1 #{status}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        socket.close
      end
    end
    result = begin
      source(url: "http://127.0.0.1:#{server.addr[1]}", timeout: 2, **options).fetch
    rescue Moolkha::SourceError => e
      e
    end
    [result, requests]
  ensure
    thread&.kill
    server&.close
  end

  def ok(data) = ["200 OK", JSON.generate(data)]

  def test_reads_a_coin
    row = parse([ROW]).first
    assert_equal ["bitcoin", "Bitcoin", "BTC", 1], [row.id, row.name, row.symbol, row.rank]
    assert_equal [BigDecimal("49412"), BigDecimal("994378770685"), BigDecimal("0.05488")], [row.price, row.market_cap, row.change_24h]
    assert_equal Time.utc(2026, 12, 26, 0, 58, Rational(44_123, 1000)), row.as_of
  end

  def test_very_small_prices_keep_their_digits
    body = JSON.generate([ROW]).sub("49412", "2.21818e-10")
    assert_equal BigDecimal("0.000000000221818"), parse(body).first.price
  end

  def test_an_unusable_price_or_time_gives_a_coin_without_a_price
    [{ current_price: 0 }, { current_price: -1 }, { current_price: nil }, { current_price: "49412" },
     { last_updated: nil }, { last_updated: "yesterday" }, { last_updated: 5 }].each do |change|
      bad = parse([ROW.merge(id: "good"), ROW.merge(change)]).last
      assert_equal ["bitcoin", nil, nil], [bad.id, bad.price, bad.as_of], change.inspect
    end
  end

  def test_what_the_provider_does_not_know_is_nil_and_never_zero
    row = parse([ROW.merge(market_cap: 0, market_cap_rank: nil, price_change_percentage_24h: nil)]).first
    assert_equal [nil, nil, nil], [row.market_cap, row.rank, row.change_24h]
    assert_equal 0, parse([ROW.merge(price_change_percentage_24h: 0)]).first.change_24h
    assert_equal BigDecimal("-3.5"), parse([ROW.merge(price_change_percentage_24h: -3.5)]).first.change_24h
  end

  def test_a_coin_that_cannot_be_told_apart_is_left_out
    rows = parse([ROW, ROW.merge(id: "THB"), ROW.merge(id: nil), ROW.merge(id: ""), ROW.merge(id: "x", name: nil)])
    assert_equal ["bitcoin"], rows.map(&:id)
  end

  def test_an_unusable_answer_is_refused
    ["", "<html>", "{}", "null", "[]", "[1]", { status: { error_code: 429 } }, [ROW.merge(current_price: nil)]].each do |bad|
      assert_raises(Moolkha::SourceError, bad.inspect) { parse(bad) }
    end
  end

  def test_fetches_every_page_with_the_key_in_a_header
    result, requests = serve([ok(rows(250)), ok(rows(250, from: 250))], coins: 500)
    assert_equal 500, result.size
    assert_match(%r{\AGET /coins/markets\?vs_currency=usd&order=market_cap_desc&per_page=250&page=1 HTTP}, requests[0])
    assert_includes requests[1], "&page=2 "
    requests.each do |request|
      refute_includes request.lines.first, KEY
      assert_match(/^x-cg-demo-api-key: #{KEY}\r$/i, request)
    end
  end

  def test_the_paid_plan_has_its_own_address_and_header
    paid = Moolkha::CoinGecko.new(api_key: KEY, plan: :paid)
    assert_equal "https://pro-api.coingecko.com/api/v3", paid.instance_variable_get(:@url)
    _, requests = serve([ok(rows(10))], plan: :paid, coins: 10)
    assert_match(/^x-cg-pro-api-key: #{KEY}\r$/i, requests[0])
    assert_includes requests[0], "per_page=10&page=1 "
  end

  def test_a_coin_on_two_pages_is_counted_once_and_the_number_is_a_limit
    result, = serve([ok(rows(250)), ok(rows(250, from: 249))], coins: 500)
    assert_equal 499, result.size
    result, = serve([ok(rows(250)), ok(rows(250, from: 250))], coins: 300)
    assert_equal "coin-299", result.last.id
  end

  def test_names_in_any_script_survive_the_network
    result, = serve([ok([ROW.merge(name: "เหรียญ 币")])], coins: 1)
    assert_equal "เหรียญ 币", result.first.name
  end

  def test_one_failed_page_fails_the_round_without_another_request
    [["429 Too Many Requests", ""], ["500 Error", ""], ok([]), ["200 OK", "[{"]].each do |bad|
      result, requests = serve([ok(rows(250)), bad, ok(rows(250))], coins: 750)
      assert_instance_of Moolkha::SourceError, result
      assert_equal 2, requests.size, bad.first
    end
  end

  def test_the_key_is_never_shown
    error, = serve([["401 Unauthorized", %({"key":"#{KEY}"})]], coins: 1)
    client = Moolkha::CryptoClient.new(store: Moolkha::MemoryStore.new, source: source)
    market = Moolkha::Market.new(currencies: build_client, crypto: client)
    [error.message, error.full_message, error.inspect, source.inspect, source.to_s, source.pretty_inspect,
     client.inspect, client.pretty_inspect, market.inspect].each { |text| refute_includes text, KEY }

    bad_key = assert_raises(ArgumentError) { Moolkha::CoinGecko.new(api_key: "#{KEY}\n", plan: :demo) }
    refute_includes bad_key.message, KEY
  end

  def test_the_attribution_is_the_one_the_provider_asks_for
    assert_equal({ text: "Data provided by CoinGecko", url: "https://www.coingecko.com/en/api" }, Moolkha::CoinGecko::ATTRIBUTION)
  end

  def test_wrong_settings_are_refused_at_once
    [nil, "", " "].each { |key| assert_raises(ArgumentError) { Moolkha::CoinGecko.new(api_key: key, plan: :demo) } }
    assert_raises(ArgumentError) { Moolkha::CoinGecko.new(api_key: KEY, plan: :free) }
    [0, -1, 1.5, nil].each { |coins| assert_raises(ArgumentError) { source(coins: coins) } }
  end
end
