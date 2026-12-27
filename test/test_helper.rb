$LOAD_PATH.unshift File.expand_path("../lib", __dir__)
require "currency_rates"
require "minitest/autorun"
require "tmpdir"

module Helpers
  T0 = Time.utc(2026, 12, 26, 0, 2, 31)
  HOUR = 3600

  # Units per 1 USD. THB and EUR are the values of the examples in FR-2.
  RATES = {
    "USD" => "1", "THB" => "33.938962", "EUR" => "0.934596", "GBP" => "0.781931", "SGD" => "1.298868",
    "MYR" => "4.158549", "IDR" => "18430.876768", "VND" => "25963.438202", "CNY" => "6.688591",
    "HKD" => "7.838221", "JPY" => "161.894087"
  }.freeze

  # Answers with the queued rounds; an exception in the queue is raised.
  class FakeSource
    attr_reader :calls

    def initialize = (@queue, @calls = [], 0)
    def push(answer) = @queue.push(answer)

    def fetch
      @calls += 1
      answer = @queue.shift or raise "unexpected call to the provider"
      answer.is_a?(Exception) ? raise(answer) : answer
    end
  end

  def feed(changes = {}, as_of: T0, without: [])
    rates = RATES.merge(changes).except(*without).transform_values { |v| BigDecimal(v) }
    CurrencyRates::ExchangeRateApi::Feed.new(as_of: as_of, rates: rates)
  end

  def build_client(store: CurrencyRates::MemoryStore.new)
    @now = T0 + HOUR
    @source = FakeSource.new
    @alerts = []
    CurrencyRates::Client.new(store: store, source: @source, clock: -> { @now },
                              on_alert: ->(event, details) { @alerts << [event, details] })
  end

  def refresh_with(client, answer)
    @source.push(answer)
    client.refresh
  end

  # Coins in the order of their market cap. BTC has the price of the examples in PR-4.
  COINS = {
    "bitcoin" => ["Bitcoin", "btc", "49412"], "ethereum" => ["Ethereum", "eth", "1650.25"],
    "mantle" => ["Mantle", "mnt", "0.61"], "tiny" => ["Tiny", "tny", "0.000000000221818"]
  }.freeze

  def coin(id, price: COINS.fetch(id)[2], as_of: @now - 60, market_cap: nil, change: "1.5")
    name, symbol, = COINS.fetch(id, [id.capitalize, id])
    rank = COINS.keys.index(id)&.succ
    CurrencyRates::CoinGecko::Row.new(
      id: id, name: name, symbol: symbol.upcase, rank: rank, price: price && BigDecimal(price), as_of: price && as_of,
      market_cap: BigDecimal(market_cap || 1_000_000 - 1000 * rank.to_i), change_24h: change && BigDecimal(change)
    )
  end

  # One round with every coin of COINS; `prices` replaces some of the prices.
  def round(prices = {}, without: [], as_of: @now - 60)
    (COINS.keys - without).map { |id| coin(id, price: prices.fetch(id, COINS[id][2]), as_of: as_of) }
  end

  def build_crypto(store: CurrencyRates::MemoryStore.new)
    @now ||= T0 + HOUR
    @crypto_source = FakeSource.new
    @crypto_alerts = []
    CurrencyRates::CryptoClient.new(store: store, source: @crypto_source, clock: -> { @now },
                                    on_alert: ->(event, details) { @crypto_alerts << [event, details] })
  end

  def refresh_crypto(client, answer)
    @crypto_source.push(answer)
    client.refresh
  end

  def assert_unavailable(reason, currency = nil, &block)
    error = assert_raises(CurrencyRates::RateUnavailable, &block)
    assert_equal reason, error.reason
    currency ? assert_equal(currency, error.currency) : assert_nil(error.currency)
  end
end
