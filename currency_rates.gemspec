$:.push File.expand_path("../lib", __FILE__)

# Maintain your gem's version:
require "currency_rates/version"

# Describe your gem and declare its dependencies:
Gem::Specification.new do |s|
  s.name        = "currency_rates"
  s.version     = CurrencyRates::VERSION
  s.authors     = ["Arnon Hongklay"]
  s.email       = ["arnon@hongklay.com"]
  s.homepage    = "TODO"
  s.summary     = "Reference exchange rates for display and estimates."
  s.description = "Reference exchange rates for display and estimates, not for real-money transactions. Early stage: no working features yet."
  s.license     = "MIT"

  s.files = Dir["{app,config,db,lib}/**/*", "MIT-LICENSE", "Rakefile", "README.md"]

  s.add_dependency "rails", "~> 5.1.1"

  s.add_development_dependency "pg"
end
