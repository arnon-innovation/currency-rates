module CurrencyRates
  class Error < StandardError; end

  # The caller's input. Messages never repeat the amount, so it cannot reach a log.
  class InvalidAmount < Error; end
  class UnsupportedCurrency < Error; end
  class SameCurrency < Error; end

  # Neither a supported currency nor a coin the provider listed.
  class UnsupportedAsset < Error; end

  # There is no rate that may be shown. `reason` is one of:
  #   :no_data - nothing has been fetched yet
  #   :stale   - the rates are older than the limit
  #   :missing - the provider's last answer had no usable rate for the currency
  #   :held    - the rate changed too much and waits for a check
  # `currency` is the currency code or coin id it concerns, or nil when it concerns all currencies.
  class RateUnavailable < Error
    attr_reader :reason, :currency

    def initialize(reason, message, currency: nil)
      @reason = reason
      @currency = currency
      super(message)
    end
  end

  # The provider could not be reached, or its answer cannot be used.
  class SourceError < Error; end

  # The stored data cannot be read.
  class StoreError < Error; end

  # `approve` was called for a rate that is not held, or no longer has the value that was checked.
  class NotHeld < Error; end
end
