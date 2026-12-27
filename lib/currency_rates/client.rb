require "forwardable"

module CurrencyRates
  # A rate that changed too much since the last accepted one. Both values are units per 1 USD.
  HeldRate = Data.define(:currency, :units_per_usd, :previous, :as_of) do
    def change_percent = ((units_per_usd - previous) / previous * 100).round(2)
  end

  # What a refresh did. `error` is set only when it failed.
  Refresh = Data.define(:as_of, :missing, :held, :error) do
    def ok? = error.nil?
  end

  # Only `refresh` calls the provider. Run it on a schedule, never from a page view:
  # everything else reads the store.
  #
  # `on_alert` is called with an event and its details, once per problem:
  #   :rates_held  { rates: [HeldRate, ...] }
  #   :rates_stale { as_of: Time }
  # If it raises, the error reaches the caller of `refresh`; the rates are already stored,
  # and the alert is sent again by the next refresh.
  class Client
    extend Forwardable

    MAX_AGE = 48 * 60 * 60
    MAX_CHANGE = BigDecimal("0.10")
    CLOCK_TOLERANCE = 60 * 60
    WARN = ->(event, details) { warn("[currency_rates] #{event}: #{details}") }

    def_delegators :snapshot, :rate, :convert, :as_of, :stale?

    # Pass `currencies: ISO_CURRENCIES` for all 153 currencies instead of the 11 of version 0.2.
    def initialize(store:, currencies: CURRENCIES, source: ExchangeRateApi.new(currencies: currencies),
                   on_alert: WARN, clock: -> { Time.now })
      @store = store
      @currencies = currencies
      @source = source
      @on_alert = on_alert
      @clock = clock
    end

    def snapshot = Snapshot.new(@store.read, max_age: MAX_AGE, clock: @clock, currencies: @currencies)

    # Fetches one round. When that fails, the last real rates stay as they are.
    def refresh
      error = nil
      begin
        feed = @source.fetch
        raise SourceError, "the provider's time is in the future" if feed.as_of > @clock.call + CLOCK_TOLERANCE

        @store.update { |state| accept(state, feed) }
      rescue SourceError => e
        error = e
      end

      send_alerts
      Refresh.new(as_of: as_of, missing: error ? [] : @currencies.keys - feed.rates.keys, held: held, error: error)
    end

    # The rates waiting for a person to check them.
    def held = held_in(@store.read)

    # Releases a held rate. Pass the value that was checked, so that a newer one that arrived
    # in the meantime is not released unseen.
    def approve(currency, units_per_usd:)
      checked = BigDecimal(units_per_usd)
      @store.update do |state|
        rate = held_in(state).find { |r| r.currency == currency && r.units_per_usd == checked }
        raise NotHeld, "no held #{currency} rate has that value; look at `held` again" unless rate

        value = { currency => rate.units_per_usd.to_s("F") }
        state.merge("rates" => state["rates"].merge(value),
                    "accepted" => state["accepted"].merge(value),
                    "held" => state["held"].except(currency),
                    "alerted_held" => state["alerted_held"] - [currency])
      end
      nil
    end

    private

    # "accepted" keeps the last accepted rate of every currency, also of one that is missing
    # or held now, so that the next one is still compared with something.
    def accept(state, feed)
      state ||= { "accepted" => {}, "alerted_held" => [] }
      if state["as_of"] && feed.as_of < Time.iso8601(state["as_of"])
        raise SourceError, "the provider's answer is older than the stored rates"
      end

      held, rates = feed.rates.partition { |code, value| jump?(state["accepted"][code], value) }.map(&:to_h)
      rates = rates.transform_values { |value| value.to_s("F") }
      held = held.to_h { |code, value| [code, { "units_per_usd" => value.to_s("F"), "previous" => state["accepted"][code] }] }

      { "as_of" => feed.as_of.iso8601, "rates" => rates, "held" => held,
        "accepted" => state["accepted"].merge(rates),
        "alerted_held" => state["alerted_held"] & held.keys, "alerted_stale" => state["alerted_stale"] }
    end

    def jump?(previous, value)
      return false unless previous

      previous = BigDecimal(previous)
      (value - previous).abs > previous * MAX_CHANGE
    end

    def held_in(state)
      return [] unless state

      state["held"].map do |code, rate|
        HeldRate.new(currency: code, units_per_usd: BigDecimal(rate["units_per_usd"]),
                     previous: BigDecimal(rate["previous"]), as_of: Time.iso8601(state["as_of"]))
      end
    end

    # A problem is marked as alerted only after `on_alert` returned.
    def send_alerts
      state = @store.read
      return unless state

      new_held = held_in(state).reject { |rate| state["alerted_held"].include?(rate.currency) }
      if new_held.any?
        @on_alert.call(:rates_held, { rates: new_held })
        @store.update { |s| s.merge("alerted_held" => s["alerted_held"] | (new_held.map(&:currency) & s["held"].keys)) }
      end

      return unless stale? && state["alerted_stale"] != state["as_of"]

      @on_alert.call(:rates_stale, { as_of: as_of })
      @store.update { |s| s.merge("alerted_stale" => state["as_of"]) }
    end
  end
end
