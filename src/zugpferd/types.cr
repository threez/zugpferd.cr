module Zugpferd
  alias MonetaryAmount = BigDecimal

  # Format a BigDecimal as a fixed-decimal string for XML content.
  # ZUGFeRD requires exactly `decimals` decimal places (default 2, quantity 4).
  def self.format_amount(amount : BigDecimal, decimals : Int32 = 2) : String
    amount.round(decimals, mode: :ties_away).format('.', "", decimal_places: decimals, only_significant: false)
  end

  # Format a unit price. EN 16931 does not limit the decimal places of prices,
  # so at least two and at most six are kept.
  def self.format_price(price : BigDecimal) : String
    format_amount(price, 6).sub(/(\.\d{2}\d*?)0+$/, "\\1")
  end
end
