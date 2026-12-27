module CurrencyRates
  # ExchangeRate-API, Open Access: daily rates against USD, no key.
  # Terms: https://www.exchangerate-api.com/terms
  class ExchangeRateApi
    include JsonSource

    URL = "https://open.er-api.com/v6/latest/USD"

    # `rates` holds units per 1 USD, only for supported currencies with a usable rate.
    Feed = Data.define(:as_of, :rates)

    def initialize(url: URL, timeout: 5, currencies: CURRENCIES)
      @uri = URI(url)
      @currencies = currencies
      @timeout = timeout
    end

    # One request, no retry. Raises SourceError.
    def fetch = parse(get(@uri, timeout: @timeout))

    def parse(body)
      data = read_json(body)
      unless data.is_a?(Hash) && data["result"] == "success" && data["base_code"] == "USD" && data["rates"].is_a?(Hash)
        raise SourceError, "the provider's answer is not a USD rate list"
      end

      time = data["time_last_update_unix"]
      raise SourceError, "the provider's answer has no time" unless time.is_a?(Integer) && time.positive?

      rates = @currencies.keys.filter_map { |code| [code, BigDecimal(data["rates"][code])] if usable?(data["rates"][code]) }.to_h
      raise SourceError, "the provider's USD rate is not 1" unless rates["USD"] == 1
      raise SourceError, "the provider's answer has no usable rate" if rates.size == 1

      Feed.new(as_of: Time.at(time).utc, rates: rates)
    end
  end
end
