require_relative "lib/currency_rates/version"

Gem::Specification.new do |s|
  s.name        = "currency_rates"
  s.version     = CurrencyRates::VERSION
  s.authors     = ["Arnon Hongklay"]
  s.email       = ["arnon@hongklay.com"]
  s.homepage    = "https://github.com/arnon-innovation/currency-rates"
  s.summary     = "Reference exchange rates and crypto prices for display and estimates."
  s.description = "Fetches, checks, stores and converts daily mid-market reference rates, and optionally crypto prices. For display and estimates, not for real-money transactions."
  s.license     = "MIT"

  # The name belongs to another author's gem on RubyGems, so this one must not be pushed there.
  s.metadata["allowed_push_host"] = "https://gems.invalid"

  s.required_ruby_version = ">= 3.3"
  s.files = Dir["lib/**/*.rb", "MIT-LICENSE", "README.md"]

  s.add_dependency "bigdecimal", ">= 3.1"
end
