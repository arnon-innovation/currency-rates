# Currency Rates

Reference exchange rates for display and estimates, not for real-money transactions.

> **Status: requirements approved, development not started.** This repository has no working features yet. The Ruby code is an empty Rails plugin skeleton from 2017: it does not fetch, store or convert rates.

## What it is for

The project defines how to show exchange rates that people can trust:

- **Traceable:** every rate shows its source and the time it applies to.
- **Honest about gaps:** missing or outdated rates are marked, never replaced with made-up numbers.
- **Clearly indicative:** rates are mid-market references, not quotes or offers to exchange money.

Currency exchange, money transfers, real-time trading rates and a public rates API are out of scope.

## Requirements

The approved requirements (v1.0) are in [docs/requirements.md](docs/requirements.md) (in Thai). They cover scope, data sources, decisions and acceptance criteria.

## Progress

As of 27 December 2026:

| Part | Status |
|---|---|
| Requirements v1.0, with decisions D1–D7 | Approved |
| Check of the effect on the rest of Rachan | Done |
| Confirmation that the data use fits the provider's terms (FR-6) | Open |
| New design of the page | Open |
| Link to the source of the rates (part of FR-3) | Added to Rachan's code, not released yet |
| Other changes to the page in the requirements | Not started |
| Ruby library in this repository | Empty, no features |

The first version changes the existing `/fx` page of Rachan, whose code is in a separate repository. A shared service or library will be considered only when a second system needs one (decision D7).

## Repository contents

| Path | Contents |
|---|---|
| `docs/requirements.md` | Approved requirements |
| `lib/` | Empty `CurrencyRates` module and version number |
| `currency_rates.gemspec` | Gem definition, pinned to Rails 5.1 |

## Using the code

There is nothing to install yet.

**Do not run `gem install currency_rates`.** The gem with that name on RubyGems is an unrelated project by another author.

Known limits of the skeleton, checked with Ruby 4.0.9:

- It does not load alongside Rails 5.1, the version it is pinned to.
- `gem build` and `rake` fail.
- There are no tests.

If a shared library is needed later, whether to update this skeleton or start fresh will be decided then.

## License

Released under the [MIT License](MIT-LICENSE).
