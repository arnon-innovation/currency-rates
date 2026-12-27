# Moolkha

Moolkha (มูลค่า, Thai for "value") is a Ruby library for daily reference exchange rates and, if you want them, crypto prices. It is for display and estimates, not for real-money transactions.

- **Traceable:** every rate and price carries the time the provider gave for it.
- **Honest about gaps:** a missing, outdated or suspicious figure is reported as unavailable, never replaced with a made-up number.
- **Clearly indicative:** figures are mid-market references, not quotes or offers to exchange money.

It covers 11 currencies by default: THB, USD, EUR, GBP, SGD, MYR, IDR, VND, CNY, HKD and JPY. You can choose [all 153](#all-153-currencies) and add [crypto](#crypto).

## Install

Needs Ruby 3.3 or newer. Add it to your `Gemfile` from this repository:

```ruby
gem "moolkha", git: "https://github.com/arnon-innovation/moolkha"
```

It is not published on RubyGems.

Up to version 0.3 this library was called `currency_rates`. `require "currency_rates"` and `CurrencyRates` still work; only the line in the `Gemfile` has to change. The gem called `currency_rates` on RubyGems is an unrelated project by another author.

## Use

```ruby
require "moolkha"

rates = Moolkha::Client.new(
  store: Moolkha::FileStore.new("rates.json"),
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

The provider requires a link on every page that shows its rates. The text and address are in `Moolkha::ATTRIBUTION`. Its [terms](https://www.exchangerate-api.com/terms) do not allow the data to be passed on, so do not build a rates API for others with this library.

### When there is no figure to show

| Error | Meaning |
|---|---|
| `InvalidAmount` | The amount is empty, zero, negative or not a number |
| `SameCurrency` | Both sides are the same |
| `UnsupportedCurrency` | The currency is not in the client's list |
| `UnsupportedAsset` | With crypto: neither a currency code nor the id of a listed coin |
| `RateUnavailable` | There is no rate that may be shown; see `reason` |

All of them are kinds of `Moolkha::Error`. The reasons are:

| `reason` | Currencies | Crypto |
|---|---|---|
| `:no_data` | Nothing has been fetched yet | The same |
| `:stale` | The rates are more than 48 hours old | This coin's price is more than 60 minutes old |
| `:missing` | The provider's last answer had no usable rate for this currency | The provider has given no usable price for this coin |
| `:held` | The rate changed by more than 10% and waits for a person | The price changed by more than 20% and has not settled |

When a result rounds to 0, `estimate.below_minimum?` is true. Show "less than `estimate.minimum`" instead of 0.

### Rates that change by more than 10%

Such a rate is hidden and `on_alert` receives `:rates_held`. The other currencies keep working. After a person has checked it, release it:

```ruby
rates.held.each { |held| puts "#{held.currency}: #{held.previous} -> #{held.units_per_usd}" }
rates.approve("THB", units_per_usd: "37.5")
```

Pass the value that was checked. If a newer one has arrived since, `approve` raises `NotHeld` and releases nothing.

`on_alert` also receives `:rates_stale` when the rates pass 48 hours. Each problem is reported once. The staleness check runs inside `refresh`, so the job must keep running for the alert to be sent.

### All 153 currencies

```ruby
rates = Moolkha::Client.new(
  store: Moolkha::FileStore.new("rates.json"),
  currencies: Moolkha::ISO_CURRENCIES
)
```

These are the currencies that the provider has and ISO 4217 lists. Amounts are rounded to the decimal places of ISO 4217. That changes one of the 11: IDR gets 2 places here, and 0 in the default list.

### Crypto

Crypto is optional and needs an API key from [CoinGecko](https://www.coingecko.com/en/api/pricing). Without it, nothing here changes for the currencies.

```ruby
crypto = Moolkha::CryptoClient.new(
  store: Moolkha::FileStore.new("crypto.json"), # not the file of the currency rates
  source: Moolkha::CoinGecko.new(api_key: ENV.fetch("COINGECKO_API_KEY"), plan: :demo), # or :paid
  on_alert: ->(event, details) { warn "#{event}: #{details}" }
)

# In a scheduled job, every 5 minutes. One round is 4 requests.
crypto.refresh

# In a page: currencies and crypto together.
market = Moolkha::Market.new(currencies: rates, crypto: crypto).snapshot

market.coins("THB").each do |coin| # the 1,000 largest by market cap
  puts [coin.name, coin.symbol, coin.price, coin.change_24h, coin.as_of, coin.status].join(" ")
end

estimate = market.convert("1000", from: "THB", to: "bitcoin")
estimate.result              # BigDecimal, 8 places for a coin
estimate.rate.from_as_of     # the time of the baht rate
estimate.rate.to_as_of       # the time of the bitcoin price
```

- **Name a coin by its id**, such as `"bitcoin"`. Symbols are refused, because several coins share one, and some are also currency codes.
- **Prices in baht** are the coin's USD price times our own USD/THB rate, so that the table and the calculator agree. If that rate cannot be used, `price` is nil and `status` is `:no_currency_rate`. Prices in USD keep working.
- **`status`** is `:ok`, `:delayed` when the price is over 15 minutes old, or the reason why `price` is nil.
- **A nil** `market_cap` or `change_24h` means the provider gave none. `change_24h` is the change of the USD price in percent.
- **A price that changes by more than 20%** is hidden. It is accepted when three new prices in a row are within 5% of each other, or when it comes back within 20%. Nobody has to release it.
- **A coin that leaves the list** stays until its last price is 60 minutes old.

`on_alert` of the crypto client receives each problem once:

| Event | Meaning |
|---|---|
| `:crypto_stale` | No round has succeeded for more than 60 minutes |
| `:crypto_hidden` | More than 10% of the coins are hidden |
| `:crypto_unsettled` | A changed price has still not settled after 60 minutes |

Show `Moolkha::CoinGecko::ATTRIBUTION` with its link near the prices. CoinGecko's [terms](https://www.coingecko.com/en/api_terms) do not allow the data to be passed on as an API, and commercial use needs a paid plan.

Keep the key out of the repository. The library sends it in a header and never puts it in an address, a log or an error message.

### Where the rates are kept

- `FileStore` keeps them in one file that several processes on the same machine can share. Currencies and crypto each need a file of their own.
- `MemoryStore` keeps them in one process, for tests.
- For anything else, such as a database, pass an object with the same `read` and `update` methods. [memory_store.rb](lib/moolkha/memory_store.rb) shows what they must do.

## Development

```bash
bundle install
```

```bash
bundle exec rake
```

The tests do not contact the providers. They pass on Ruby 3.3, 3.4 and 4.0.

## Status

As of 27 December 2026:

| Part | Status |
|---|---|
| Library, version 0.4.0 | Working, not used by any product yet |
| [Requirements for Rachan's `/fx` page](docs/requirements.md) (in Thai) | Approved |
| [Requirements for Moolkha prices](docs/requirements-moolkha-prices.md) (in Thai) | Approved; library part done, price page not started |
| PromptPay QR, slip check and money received | Planned, requirements not written |
| Crypto with a real CoinGecko key | Not tried yet |
| Both providers' answers on using their data in Moolkha | Not asked yet |
| Provider's answer on the public endpoint behind Rachan's `/fx` page (FR-6) | Asked, waiting |
| Rachan's `/fx` page | Separate work in Rachan's own repository |

The library covers the rules about data and calculation: FR-2, FR-4, FR-5 and the first point of FR-6 for `/fx`, and PR-1 to PR-8 for Moolkha. Page texts, layout and languages belong to the page.

## License

Released under the [MIT License](MIT-LICENSE).
