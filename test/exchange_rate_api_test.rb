require "test_helper"
require "socket"

class ExchangeRateApiTest < Minitest::Test
  include Helpers

  def answer(**changes)
    { result: "success", base_code: "USD", time_last_update_unix: T0.to_i,
      rates: RATES.transform_values(&:to_f).merge("USD" => 1, "KRW" => 1400.5) }.merge(changes)
  end

  def parse(data) = CurrencyRates::ExchangeRateApi.new.parse(data.is_a?(String) ? data : JSON.generate(data))

  def with_rate(json) = JSON.generate(answer).sub(/"THB":[^,}]+/, %("THB":#{json}))

  # Serves one raw HTTP response on this machine.
  def fetch_from(response, timeout: 2)
    server = TCPServer.new("127.0.0.1", 0)
    thread = Thread.new do
      socket = server.accept
      while (line = socket.gets) && line != "\r\n"; end
      response ? socket.write(response) : sleep
    ensure
      socket&.close
    end
    CurrencyRates::ExchangeRateApi.new(url: "http://127.0.0.1:#{server.addr[1]}/v6/latest/USD", timeout: timeout).fetch
  ensure
    thread&.kill
    server&.close
  end

  def http(status, body) = "HTTP/1.1 #{status}\r\nContent-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}"

  def test_reads_time_and_supported_currencies
    feed = parse(answer)
    assert_equal T0, feed.as_of
    assert_equal CurrencyRates::CURRENCIES.keys, feed.rates.keys
    assert_equal BigDecimal("33.938962"), feed.rates["THB"]
  end

  def test_numbers_keep_every_digit
    assert_equal BigDecimal("33.12345678901234567890123"), parse(with_rate("33.12345678901234567890123")).rates["THB"]
  end

  def test_an_unusable_rate_is_left_out
    ["0", "0.0", "-1", "-33.9", '"33.9"', "null", "true", "[]", "{}"].each do |bad|
      rates = parse(with_rate(bad)).rates
      refute rates.key?("THB"), bad
      assert_equal 10, rates.size
    end
  end

  def test_an_unusable_answer_is_refused
    ["", "<html>", "[]", "null", with_rate("NaN"), answer(result: "error"), answer(base_code: "EUR"), answer(rates: nil),
     answer(rates: {}), answer(rates: { "USD" => 1 }), answer(rates: { "USD" => 2, "THB" => 30 }),
     answer(time_last_update_unix: nil), answer(time_last_update_unix: 0), answer(time_last_update_unix: "x")].each do |bad|
      assert_raises(CurrencyRates::SourceError, bad.to_s[0, 60]) { parse(bad) }
    end
  end

  def test_fetches_over_http
    assert_equal BigDecimal("33.938962"), fetch_from(http("200 OK", JSON.generate(answer))).rates["THB"]
  end

  def test_http_and_network_problems
    error = assert_raises(CurrencyRates::SourceError) { fetch_from(http("429 Too Many Requests", "")) }
    assert_includes error.message, "429"
    assert_raises(CurrencyRates::SourceError) { fetch_from(http("302 Found", "")) }
    assert_raises(CurrencyRates::SourceError) { fetch_from("not http\r\n\r\n") }
    assert_raises(CurrencyRates::SourceError) { fetch_from(nil, timeout: 0.2) }

    port = TCPServer.open("127.0.0.1", 0) { |server| server.addr[1] }
    assert_raises(CurrencyRates::SourceError) { CurrencyRates::ExchangeRateApi.new(url: "http://127.0.0.1:#{port}/").fetch }
  end
end
