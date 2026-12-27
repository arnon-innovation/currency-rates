require "test_helper"
require "currency_rates"

class OldNameTest < Minitest::Test
  def test_the_name_before_version_0_4_still_works
    assert_same Moolkha, CurrencyRates
    assert_same Moolkha::Client, CurrencyRates::Client
  end
end
