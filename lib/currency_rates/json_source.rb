require "net/http"
require "openssl"

module CurrencyRates
  # What the providers have in common: one request without a retry, and numbers read as decimals.
  module JsonSource
    NETWORK_ERRORS = [SystemCallError, SocketError, IOError, Timeout::Error,
                      OpenSSL::SSL::SSLError, Net::ProtocolError, Net::HTTPBadResponse, Zlib::Error].freeze

    private

    # The messages never repeat the address or the headers, so a key cannot reach a log.
    def get(uri, timeout:, headers: {})
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                                 open_timeout: timeout, read_timeout: timeout) { |http| http.get(uri.request_uri, headers) }
      raise SourceError, "the provider answered HTTP #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response.body.to_s
    rescue *NETWORK_ERRORS => e
      raise SourceError, "the provider could not be reached (#{e.class})"
    end

    # Numbers never pass through a Float.
    def read_json(body)
      JSON.parse(body, decimal_class: BigDecimal)
    rescue JSON::ParserError
      raise SourceError, "the provider's answer is not valid JSON"
    end

    def number?(value) = value.is_a?(Integer) || (value.is_a?(BigDecimal) && value.finite?)

    def usable?(value) = number?(value) && value.positive?
  end
end
