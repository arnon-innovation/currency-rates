module CurrencyRates
  # A coin whose price changed too much since the last accepted one. Prices are in USD.
  HeldPrice = Data.define(:id, :name, :price, :previous, :since) do
    def change_percent = ((price - previous) / previous * 100).round(2)
  end

  # What a refresh of the crypto prices did. `error` is set only when it failed.
  CryptoRefresh = Data.define(:coins, :held, :error) do
    def ok? = error.nil?
  end

  # Crypto prices. Works apart from `Client`, with a store of its own, so that one provider being
  # down does not touch the other. Only `refresh` calls the provider: run it every 5 minutes.
  #
  # A price that differs more than 20% from the last accepted one is hidden. It is accepted when
  # three new prices in a row are within 5% of each other, or when it comes back within 20%.
  #
  # `on_alert` is called with an event and its details, once per problem:
  #   :crypto_stale     { fetched_at: Time }               no round has succeeded for 60 minutes
  #   :crypto_hidden    { hidden: Integer, total: Integer } over 10% of the coins are hidden
  #   :crypto_unsettled { coins: [HeldPrice, ...] }        still not accepted after 60 minutes
  # If it raises, the error reaches the caller of `refresh`; the prices are already stored, and
  # the alert is sent again by the next refresh.
  class CryptoClient
    MAX_CHANGE = BigDecimal("0.20")
    STEADY_ROUNDS = 3
    STEADY_CHANGE = BigDecimal("0.05")
    MAX_HIDDEN = Rational(1, 10)
    ALERT_AFTER = 60 * 60
    CLOCK_TOLERANCE = 5 * 60

    def initialize(store:, source:, on_alert: Client::WARN, clock: -> { Time.now })
      @store = store
      @source = source
      @on_alert = on_alert
      @clock = clock
    end

    def snapshot = CryptoSnapshot.new(read, clock: @clock)

    # Fetches one round. When that fails, the last real prices stay as they are.
    def refresh
      error = nil
      begin
        rows = @source.fetch
        @store.update { |state| accept(check(state), rows) }
      rescue SourceError => e
        error = e
      end

      send_alerts(round_succeeded: error.nil?)
      CryptoRefresh.new(coins: error ? 0 : rows.size, held: held, error: error)
    end

    # The coins that are hidden because their price changed too much.
    def held = held_in(read)

    private

    def read = check(@store.read)

    def check(state)
      raise StoreError, "the store does not hold crypto prices; give each client its own" if state && !state["coins"].is_a?(Hash)

      state
    end

    # "accepted" keeps the last accepted price of every coin, also of one that left the list,
    # so that the next one is still compared with something.
    def accept(state, rows)
      state ||= { "coins" => {}, "accepted" => {}, "alerted" => [] }
      now = @clock.call
      if rows.none? { |row| priced?(row, now) }
        raise SourceError, "the provider's answer has no price with a usable time"
      end

      coins = rows.to_h { |row| [row.id, entry(row, state["coins"][row.id], state["accepted"][row.id], now)] }
      # The ranking can move between two pages of one round, which hides a coin from it. So a coin
      # that is not in the answer keeps its real price until that is too old to show.
      coins = state["coins"].select { |id, old| !coins.key?(id) && recent?(old, now) }.merge(coins)

      settled = coins.reject { |_, coin| coin["held"] || coin["price"].nil? }.transform_values { |coin| coin["price"] }
      state.merge("fetched_at" => now.utc.iso8601, "coins" => coins, "accepted" => state["accepted"].merge(settled))
    end

    def priced?(row, now) = !row.price.nil? && row.as_of <= now + CLOCK_TOLERANCE

    def recent?(old, now) = !old["price"].nil? && now - Time.iso8601(old["as_of"]) <= CryptoSnapshot::MAX_AGE

    # Only a price with a newer time replaces the stored one or counts as a new round. A provider
    # that repeats one wrong price does not make it right.
    def entry(row, old, accepted, now)
      about = { "name" => row.name, "symbol" => row.symbol, "rank" => row.rank }
      newer = priced?(row, now) && (old.nil? || old["price"].nil? || row.as_of > Time.iso8601(old["as_of"]))
      return (old || { "price" => nil }).merge(about) unless newer

      about.merge("price" => row.price.to_s("F"), "market_cap" => row.market_cap&.to_s("F"),
                  "change_24h" => row.change_24h&.to_s("F"), "as_of" => row.as_of.iso8601(9),
                  "held" => hold(row.price, old && old["held"], accepted, now)).compact
    end

    # What to remember about a price that has to wait, or nil when it is accepted.
    def hold(price, held, accepted, now)
      return if accepted.nil? || (price - BigDecimal(accepted)).abs <= BigDecimal(accepted) * MAX_CHANGE

      held ||= { "since" => now.utc.iso8601, "prices" => [], "alerted" => false }
      prices = (held["prices"].map { |value| BigDecimal(value) } + [price]).last(STEADY_ROUNDS)
      return if prices.size == STEADY_ROUNDS && prices.max - prices.min <= prices.min * STEADY_CHANGE

      held.merge("prices" => prices.map { |value| value.to_s("F") })
    end

    def held_in(state, &wanted)
      return [] unless state

      state["coins"].select { |_, coin| coin["held"] && (wanted.nil? || wanted.call(coin["held"])) }.map do |id, coin|
        HeldPrice.new(id: id, name: coin["name"], price: BigDecimal(coin["price"]),
                      previous: BigDecimal(state["accepted"][id]), since: Time.iso8601(coin["held"]["since"]))
      end
    end

    def send_alerts(round_succeeded:)
      state = read
      return unless state

      alert_unsettled(state)
      fetched_at = Time.iso8601(state["fetched_at"])
      alert_once(state, "crypto_stale", @clock.call - fetched_at > ALERT_AFTER) { { fetched_at: fetched_at } }
      # While the provider is down every coin grows old, which is the problem above, not a second one.
      return unless round_succeeded

      coins = snapshot.coins
      hidden = coins.count { |coin| coin.price.nil? }
      alert_once(state, "crypto_hidden", hidden > coins.size * MAX_HIDDEN) { { hidden: hidden, total: coins.size } }
    end

    # A problem is marked as alerted only after `on_alert` returned, and forgotten when it is over.
    def alert_once(state, event, problem)
      return if problem == state["alerted"].include?(event)

      @on_alert.call(event.to_sym, yield) if problem
      @store.update { |s| s.merge("alerted" => problem ? s["alerted"] | [event] : s["alerted"] - [event]) }
    end

    def alert_unsettled(state)
      now = @clock.call
      late = held_in(state) { |held| !held["alerted"] && now - Time.iso8601(held["since"]) >= ALERT_AFTER }
      return if late.empty?

      @on_alert.call(:crypto_unsettled, { coins: late })
      @store.update do |s|
        marked = s["coins"].slice(*late.map(&:id)).select { |_, coin| coin["held"] }
                           .transform_values { |coin| coin.merge("held" => coin["held"].merge("alerted" => true)) }
        s.merge("coins" => s["coins"].merge(marked))
      end
    end
  end
end
