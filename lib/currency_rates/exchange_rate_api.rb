require "net/http"
require "openssl"

module CurrencyRates
  # ExchangeRate-API, Open Access: daily rates against USD, no key.
  # Terms: https://www.exchangerate-api.com/terms
  class ExchangeRateApi
    URL = "https://open.er-api.com/v6/latest/USD"

    # `rates` holds units per 1 USD, only for supported currencies with a usable rate.
    Feed = Data.define(:as_of, :rates)

    NETWORK_ERRORS = [SystemCallError, SocketError, IOError, Timeout::Error,
                      OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse, Zlib::Error].freeze

    def initialize(url: URL, timeout: 5)
      @uri = URI(url)
      @timeout = timeout
    end

    # One request, no retry. Raises SourceError.
    def fetch = parse(get)

    # Numbers are read as decimals; they never pass through a Float.
    def parse(body)
      data = JSON.parse(body, decimal_class: BigDecimal)
      unless data.is_a?(Hash) && data["result"] == "success" && data["base_code"] == "USD" && data["rates"].is_a?(Hash)
        raise SourceError, "the provider's answer is not a USD rate list"
      end

      time = data["time_last_update_unix"]
      raise SourceError, "the provider's answer has no time" unless time.is_a?(Integer) && time.positive?

      rates = CURRENCIES.keys.filter_map { |code| [code, BigDecimal(data["rates"][code])] if usable?(data["rates"][code]) }.to_h
      raise SourceError, "the provider's USD rate is not 1" unless rates["USD"] == 1
      raise SourceError, "the provider's answer has no usable rate" if rates.size == 1

      Feed.new(as_of: Time.at(time).utc, rates: rates)
    rescue JSON::ParserError
      raise SourceError, "the provider's answer is not valid JSON"
    end

    private

    def get
      response = Net::HTTP.start(@uri.host, @uri.port, use_ssl: @uri.scheme == "https",
                                 open_timeout: @timeout, read_timeout: @timeout) { |http| http.get(@uri.request_uri) }
      raise SourceError, "the provider answered HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response.body.to_s
    rescue *NETWORK_ERRORS => e
      raise SourceError, "the provider could not be reached (#{e.class})"
    end

    def usable?(value) = (value.is_a?(Integer) || (value.is_a?(BigDecimal) && value.finite?)) && value.positive?
  end
end
