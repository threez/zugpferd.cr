require "spec"
require "../src/zugpferd"
require "./support/mustang_validator"

module SpecHelper
  FIXTURE_DIR = File.join(__DIR__, "fixtures")

  def self.fixture(profile : String, filename : String) : String
    path = File.join(FIXTURE_DIR, profile, filename)
    File.read(path)
  end

  def self.fixture_files(profile : String) : Array(String)
    dir = File.join(FIXTURE_DIR, profile)
    return [] of String unless Dir.exists?(dir)
    Dir[File.join(dir, "*.xml")]
  end

  # Returns a minimal valid invoice for the given profile, used across specs.
  def self.minimal_invoice(profile : Zugpferd::Profile = Zugpferd::Profile::MINIMUM) : Zugpferd::Invoice
    net = BigDecimal.new("100.00")
    vat = BigDecimal.new("19.00")

    Zugpferd::Invoice.build(profile) do |inv|
      inv.document = Zugpferd::ExchangedDocument.new(
        id: "INV-001",
        issue_date: Time.utc(2025, 1, 15),
        buyer_reference: profile == Zugpferd::Profile::XRECHNUNG ? "LEITWEG-001" : nil
      )

      addr = Zugpferd::TradeAddress.new("Berlin", "DE", postcode: "10115", line_one: "Musterstr. 1")

      inv.seller = Zugpferd::TradeParty.new(
        "Muster GmbH",
        address: addr,
        tax_registrations: [Zugpferd::TaxRegistration.new(Zugpferd::TaxRegistration::SchemeID::VA, "DE123456789")],
        electronic_address: "seller@example.de"
      )

      inv.buyer = Zugpferd::TradeParty.new(
        "Kunde AG",
        address: addr,
        electronic_address: "buyer@example.de"
      )

      taxes = [
        Zugpferd::ApplicableTradeTax.new(
          calculated_amount: vat,
          basis_amount: net,
          category_code: Zugpferd::ApplicableTradeTax::CategoryCode::S,
          rate_applicable_percent: BigDecimal.new("19.00")
        ),
      ]

      inv.settlement = Zugpferd::TradeSettlement.new(
        currency_code: "EUR",
        taxes: taxes,
        line_total_amount: net,
        tax_basis_total_amount: net,
        tax_total_amount: vat,
        grand_total_amount: net + vat,
        due_payable_amount: net + vat,
        payment_means_code: "58",
        payee_iban: "DE89370400440532013000",
        # BR-CO-25: due date required when due payable amount > 0
        due_date: Time.utc(2025, 2, 14)
      )

      # BR-FX-EN-04: delivery date (or invoicing period) required for BASIC+
      if profile.at_least?(Zugpferd::Profile::BASIC)
        inv.delivery_date = Time.utc(2025, 1, 15)
      end

      if profile.at_least?(Zugpferd::Profile::BASIC)
        inv.add_line_item Zugpferd::SupplyChainTradeLineItem.new(
          position: 1,
          name: "Consulting",
          billed_quantity: BigDecimal.new("1"),
          unit_code: "HUR",
          net_price: net,
          tax_category_code: Zugpferd::ApplicableTradeTax::CategoryCode::S,
          tax_rate_percent: BigDecimal.new("19.00")
        )
      end
    end
  end

  # Returns an invoice for the given profile that sets all optional fields.
  def self.full_invoice(profile : Zugpferd::Profile) : Zugpferd::Invoice
    s = Zugpferd::ApplicableTradeTax::CategoryCode::S
    vat = BigDecimal.new("19")
    allowance = Zugpferd::SpecifiedTradeAllowanceCharge.new(false, BigDecimal.new("10"), s,
      reason: "Rabatt", reason_code: "95", tax_rate_percent: vat)
    charge = Zugpferd::SpecifiedTradeAllowanceCharge.new(true, BigDecimal.new("5"), s,
      reason: "Fracht", reason_code: "FC", tax_rate_percent: vat)

    invoice = minimal_invoice(profile)
    invoice.document = Zugpferd::ExchangedDocument.new(id: "INV-002", issue_date: Time.utc(2025, 1, 15),
      notes: ["A <note> & more"], buyer_reference: "04011000-12345-34")
    invoice.buyer_order_reference = "PO-1"
    if profile.at_least?(Zugpferd::Profile::BASIC_WL)
      invoice.contract_reference = "C-1"
      invoice.despatch_advice_reference = "D-1"
      invoice.delivery_date = Time.utc(2025, 1, 15)
    end

    {invoice.seller, invoice.buyer}.each_with_index do |party, i|
      party.global_id = "4000001123452"
      party.global_id_scheme = "0088"
      party.contact_name = "Erika Mustermann"
      party.contact_phone = "+49 30 123456"
      party.contact_email = "erika@example.de"
      i == 0 ? (invoice.seller = party) : (invoice.buyer = party)
    end

    # 1000 x 1.2345 - 10 + 5
    invoice.settlement = Zugpferd::TradeSettlement.new(
      currency_code: "EUR",
      taxes: [Zugpferd::ApplicableTradeTax.new(BigDecimal.new("233.61"), BigDecimal.new("1229.50"), s, rate_applicable_percent: vat)],
      line_total_amount: BigDecimal.new("1234.50"),
      tax_basis_total_amount: BigDecimal.new("1229.50"),
      tax_total_amount: BigDecimal.new("233.61"),
      grand_total_amount: BigDecimal.new("1463.11"),
      due_payable_amount: BigDecimal.new("1463.11"),
      allowance_total_amount: BigDecimal.new("10"),
      charge_total_amount: BigDecimal.new("5"),
      allowance_charges: [allowance, charge],
      payment_reference: "INV-002",
      payment_means_code: "58",
      payee_iban: "DE89370400440532013000",
      payee_bic: "COBADEFFXXX",
      payee_name: "Muster GmbH",
      payment_terms_note: "30 days",
      due_date: Time.utc(2025, 2, 14)
    )

    if profile.at_least?(Zugpferd::Profile::BASIC)
      # only EXTENDED allows a reason at the price
      reason = profile.extended? ? "Rabatt" : nil
      invoice.line_items = [Zugpferd::SupplyChainTradeLineItem.new(1, "Screw", BigDecimal.new("1000"), "C62",
        BigDecimal.new("1.2345"), s,
        tax_rate_percent: vat,
        description: "A small screw",
        seller_assigned_id: "S-1",
        buyer_assigned_id: "B-1",
        note: "A line note",
        gross_price: BigDecimal.new("1.5"),
        allowance_charges: [Zugpferd::SpecifiedTradeAllowanceCharge.new(false, BigDecimal.new("0.2655"), s, reason: reason)]
      )]
    end
    invoice
  end
end
