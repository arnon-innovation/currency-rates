module CurrencyRates
  # The currencies of version 0.2, with the decimal places a converted amount is rounded to.
  # This is the default of `Client`, so a system that already uses it sees no change.
  CURRENCIES = {
    "THB" => 2, "USD" => 2, "EUR" => 2, "GBP" => 2, "SGD" => 2, "MYR" => 2,
    "IDR" => 0, "VND" => 0, "CNY" => 2, "HKD" => 2, "JPY" => 0
  }.freeze

  # Every currency that the provider has and ISO 4217 lists (17 September 2026), with the decimal
  # places of ISO 4217. XDR is left out: it is not money that people spend.
  # IDR has 2 places here and 0 in CURRENCIES, which version 0.2 already used.
  ISO_CURRENCIES = {
    0 => %w[BIF CLP DJF GNF ISK JPY KMF KRW PYG RWF UGX VND VUV XAF XOF XPF],
    2 => %w[
      AED AFN ALL AMD AOA ARS AUD AWG AZN BAM BBD BDT BMD BND BOB BRL BSD BTN BWP BYN
      BZD CAD CDF CHF CNY COP CRC CUP CVE CZK DKK DOP DZD EGP ERN ETB EUR FJD FKP GBP
      GEL GHS GIP GMD GTQ GYD HKD HNL HTG HUF IDR ILS INR IRR JMD KES KGS KHR KYD KZT
      LAK LBP LKR LRD LSL MAD MDL MGA MKD MMK MNT MOP MRU MUR MVR MWK MXN MYR MZN NAD
      NGN NIO NOK NPR NZD PAB PEN PGK PHP PKR PLN QAR RON RSD RUB SAR SBD SCR SDG SEK
      SGD SHP SLE SOS SRD SSP STN SYP SZL THB TJS TMT TOP TRY TTD TWD TZS UAH USD UYU
      UZS VES WST XCD XCG YER ZAR ZMW ZWG
    ],
    3 => %w[BHD IQD JOD KWD LYD OMR TND],
    4 => %w[CLF]
  }.flat_map { |places, codes| codes.map { |code| [code, places] } }.sort.to_h.freeze
end
