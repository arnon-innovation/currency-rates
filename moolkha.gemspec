require_relative "lib/moolkha/version"

Gem::Specification.new do |s|
  s.name        = "moolkha"
  s.version     = Moolkha::VERSION
  s.authors     = ["Arnon Hongklay"]
  s.email       = ["arnon@hongklay.com"]
  s.homepage    = "https://github.com/arnon-innovation/moolkha"
  s.summary     = "Reference exchange rates and crypto prices for display and estimates."
  s.description = "Fetches, checks, stores and converts daily mid-market reference rates, and optionally crypto prices. For display and estimates, not for real-money transactions."
  s.license     = "MIT"

  # Not published yet. This stops an accidental push to RubyGems.
  s.metadata["allowed_push_host"] = "https://gems.invalid"

  s.required_ruby_version = ">= 3.3"
  s.files = Dir["lib/**/*.rb", "MIT-LICENSE", "README.md"]

  s.add_dependency "bigdecimal", ">= 3.1"
end
