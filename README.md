# Currency Rates

A Ruby library for daily reference exchange rates. It is for display and estimates, not for real-money transactions.

- **Traceable:** every rate carries the time the provider gave for it.
- **Honest about gaps:** a missing, outdated or suspicious rate is reported as unavailable, never replaced with a made-up number.
- **Clearly indicative:** rates are mid-market references, not quotes or offers to exchange money.

It covers 11 currencies: THB, USD, EUR, GBP, SGD, MYR, IDR, VND, CNY, HKD and JPY.

## Install

Needs Ruby 3.3 or newer. Add it to your `Gemfile` from this repository:

```ruby
gem "currency_rates", git: "https://github.com/arnon-innovation/currency-rates"
```

**Do not run `gem install currency_rates`.** The gem with that name on RubyGems is an unrelated project by another author.

## Use

```ruby
require "currency_rates"

rates = CurrencyRates::Client.new(
  store: CurrencyRates::FileStore.new("rates.json"),
  on_alert: ->(event, details) { warn "#{event}: #{details}" } # send this to a person
)

# In a scheduled job, about once an hour. This is the only call that contacts the provider.
result = rates.refresh
warn result.error.message unless result.ok?

# In a page. These only read the store.
rate = rates.rate("USD", "THB")
rate.value                       # BigDecimal, THB for 1 USD
rate.as_of.getlocal("+07:00")    # the provider's time, in Thai time

estimate = rates.convert("1000", from: "USD", to: "THB")
estimate.result                  # BigDecimal, rounded to 2 places for THB
```

For a page with several figures, take one `snapshot = rates.snapshot` and call `rate` and `convert` on it, so that they all come from the same round.

Pass amounts as a String, an Integer or a BigDecimal. A Float is refused because it has already lost digits.

### Show the source

The provider requires a link on every page that shows its rates. The text and address are in `CurrencyRates::ATTRIBUTION`. Its [terms](https://www.exchangerate-api.com/terms) do not allow the data to be passed on, so do not build a rates API for others with this library.

### When there is no figure to show

| Error | Meaning |
|---|---|
| `InvalidAmount` | The amount is empty, zero, negative or not a number |
| `SameCurrency` | Both currencies are the same |
| `UnsupportedCurrency` | The currency is not one of the 11 |
| `RateUnavailable` | There is no rate that may be shown; see `reason` |

All of them are kinds of `CurrencyRates::Error`. The reasons are:

| `reason` | Meaning |
|---|---|
| `:no_data` | Nothing has been fetched yet |
| `:stale` | The rates are more than 48 hours old |
| `:missing` | The provider's last answer had no usable rate for this currency |
| `:held` | The rate changed by more than 10% and waits for a check |

### Rates that change by more than 10%

Such a rate is hidden and `on_alert` receives `:rates_held`. The other currencies keep working. After a person has checked it, release it:

```ruby
rates.held.each { |held| puts "#{held.currency}: #{held.previous} -> #{held.units_per_usd}" }
rates.approve("THB", units_per_usd: "37.5")
```

Pass the value that was checked. If a newer one has arrived since, `approve` raises `NotHeld` and releases nothing.

`on_alert` also receives `:rates_stale` when the rates pass 48 hours. Each problem is reported once. The staleness check runs inside `refresh`, so the job must keep running for the alert to be sent.

### Where the rates are kept

- `FileStore` keeps them in one file that several processes on the same machine can share.
- `MemoryStore` keeps them in one process, for tests.
- For anything else, such as a database, pass an object with the same `read` and `update` methods. [memory_store.rb](lib/currency_rates/memory_store.rb) shows what they must do.

## Development

```bash
bundle install
```

```bash
bundle exec rake
```

The tests do not contact the provider. They pass on Ruby 3.3, 3.4 and 4.0.

## Status

As of 27 December 2026:

| Part | Status |
|---|---|
| Library, version 0.2.0 | Working, not used by any product yet |
| [Requirements](docs/requirements.md) (in Thai) | Approved |
| Provider's answer on the public endpoint behind Rachan's `/fx` page (FR-6) | Asked, waiting |
| Rachan's `/fx` page | Separate work in Rachan's own repository |

The library covers the rules about data and calculation in the requirements (FR-2, FR-4, FR-5 and the first point of FR-6). Page texts, layout and languages belong to the page.

## License

Released under the [MIT License](MIT-LICENSE).
