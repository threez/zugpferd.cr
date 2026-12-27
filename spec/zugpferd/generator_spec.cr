require "../spec_helper"

describe Zugpferd::Generator do
  describe "MINIMUM profile" do
    it "produces well-formed XML with correct root element" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::MINIMUM).to_xml
      doc = XML.parse(xml_str)
      doc.first_element_child.try(&.name).should eq("CrossIndustryInvoice")
    end

    it "embeds the correct MINIMUM profile guideline ID" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::MINIMUM).to_xml
      xml_str.should contain("urn:factur-x.eu:1p0:minimum")
    end

    it "includes invoice number" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::MINIMUM).to_xml
      xml_str.should contain("INV-001")
    end

    it "formats issue date as YYYYMMDD with format 102" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::MINIMUM).to_xml
      xml_str.should contain("20250115")
      xml_str.should contain(%(format="102"))
    end

    it "includes seller and buyer names" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::MINIMUM).to_xml
      xml_str.should contain("Muster GmbH")
      xml_str.should contain("Kunde AG")
    end

    it "includes monetary totals" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::MINIMUM).to_xml
      xml_str.should contain("119.00") # grand total
    end
  end

  describe "EN16931 profile" do
    it "includes line items" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931).to_xml
      xml_str.should contain("IncludedSupplyChainTradeLineItem")
      xml_str.should contain("Consulting")
    end

    it "embeds EN16931 guideline URI" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931).to_xml
      xml_str.should contain("en16931")
    end

    it "includes VAT tax breakdown" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931).to_xml
      xml_str.should contain("ApplicableTradeTax")
      xml_str.should contain("19.00")
    end

    it "includes payment means with IBAN" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931).to_xml
      xml_str.should contain("DE89370400440532013000")
    end
  end

  describe "invoice type code" do
    it "defaults to 380 (commercial invoice)" do
      xml_str = SpecHelper.minimal_invoice.to_xml
      xml_str.should contain("<ram:TypeCode>380</ram:TypeCode>")
    end
  end

  describe "VAT category code" do
    it "renders S (standard rate) correctly" do
      xml_str = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931).to_xml
      xml_str.should contain("<ram:CategoryCode>S</ram:CategoryCode>")
    end
  end

  describe "writer parity" do
    it "emits payee_name as ram:AccountName" do
      s = SpecHelper.minimal_invoice.settlement
      settlement = Zugpferd::TradeSettlement.new(
        currency_code: s.currency_code,
        taxes: s.taxes,
        line_total_amount: s.line_total_amount,
        tax_basis_total_amount: s.tax_basis_total_amount,
        tax_total_amount: s.tax_total_amount,
        grand_total_amount: s.grand_total_amount,
        due_payable_amount: s.due_payable_amount,
        payment_means_code: "58",
        payee_iban: "DE89370400440532013000",
        payee_name: "Max Mustermann"
      )
      invoice = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931)
      invoice.settlement = settlement
      xml_str = invoice.to_xml
      xml_str.should contain("<ram:AccountName>Max Mustermann</ram:AccountName>")
    end

    it "emits PayeePartyCreditorFinancialAccount when only payee_name is set" do
      s = SpecHelper.minimal_invoice.settlement
      settlement = Zugpferd::TradeSettlement.new(
        currency_code: s.currency_code,
        taxes: s.taxes,
        line_total_amount: s.line_total_amount,
        tax_basis_total_amount: s.tax_basis_total_amount,
        tax_total_amount: s.tax_total_amount,
        grand_total_amount: s.grand_total_amount,
        due_payable_amount: s.due_payable_amount,
        payment_means_code: "58",
        payee_name: "Max Mustermann"
      )
      # EN16931+ is required — the XSDs of the lower profiles do not allow the name
      invoice = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931)
      invoice.settlement = settlement
      xml_str = invoice.to_xml
      xml_str.should contain("PayeePartyCreditorFinancialAccount")
      xml_str.should contain("<ram:AccountName>Max Mustermann</ram:AccountName>")
    end

    it "emits line-item allowance charges inside GrossPriceProductTradePrice" do
      ac = Zugpferd::SpecifiedTradeAllowanceCharge.new(
        charge: false,
        actual_amount: BigDecimal.new("10.00"),
        tax_category_code: Zugpferd::ApplicableTradeTax::CategoryCode::S,
        reason: "Discount"
      )
      item = Zugpferd::SupplyChainTradeLineItem.new(
        position: 1,
        name: "Consulting",
        billed_quantity: BigDecimal.new("1"),
        unit_code: "HUR",
        net_price: BigDecimal.new("100.00"),
        tax_category_code: Zugpferd::ApplicableTradeTax::CategoryCode::S,
        tax_rate_percent: BigDecimal.new("19.00"),
        allowance_charges: [ac]
      )
      invoice = SpecHelper.minimal_invoice(Zugpferd::Profile::BASIC)
      invoice.line_items = [item]
      xml_str = invoice.to_xml
      xml_str.should contain("GrossPriceProductTradePrice")
      xml_str.should contain("AppliedTradeAllowanceCharge")
      xml_str.should contain("Discount")
    end
  end

  describe "amounts" do
    it "does not group digits" do
      Zugpferd.format_amount(BigDecimal.new("1234567.8")).should eq("1234567.80")
      Zugpferd.format_amount(BigDecimal.new("1000"), 4).should eq("1000.0000")

      xml = SpecHelper.full_invoice(Zugpferd::Profile::EN16931).to_xml
      xml.should contain("<ram:GrandTotalAmount>1463.11</ram:GrandTotalAmount>")
      xml.should contain(">1000.0000</ram:BilledQuantity>")
    end

    it "rounds half away from zero" do
      Zugpferd.format_amount(BigDecimal.new("1.005")).should eq("1.01")
      Zugpferd.format_amount(BigDecimal.new("1.015")).should eq("1.02")
      Zugpferd.format_amount(BigDecimal.new("-1.005")).should eq("-1.01")
      Zugpferd.format_amount(BigDecimal.new("-0.001")).should eq("0.00")
    end

    it "keeps the decimals of unit prices" do
      invoice = SpecHelper.full_invoice(Zugpferd::Profile::EN16931)
      xml = invoice.to_xml
      xml.should contain("<ram:ChargeAmount>1.2345</ram:ChargeAmount>")
      xml.should contain("<ram:ChargeAmount>1.50</ram:ChargeAmount>")
      xml.should contain("<ram:ActualAmount>0.2655</ram:ActualAmount>")
      Zugpferd::Reader.from_xml(xml).line_items.first.line_total.should eq(BigDecimal.new("1234.5"))
    end
  end

  it "emits the amount of an allowance or charge before its reason" do
    xml = SpecHelper.full_invoice(Zugpferd::Profile::EXTENDED).to_xml
    {"AppliedTradeAllowanceCharge", "SpecifiedTradeAllowanceCharge"}.each do |name|
      XML.parse(xml).xpath_nodes("//*[local-name() = '#{name}']").each do |node|
        names = node.children.select(&.element?).map(&.name)
        (names & ["ActualAmount", "ReasonCode", "Reason"]).should eq(["ActualAmount", "ReasonCode", "Reason"] & names)
      end
    end
  end

  it "omits elements that the profile does not allow" do
    elements = {
      "IncludedNote"                     => Zugpferd::Profile::BASIC_WL,
      "ContractReferencedDocument"       => Zugpferd::Profile::BASIC_WL,
      "ActualDeliverySupplyChainEvent"   => Zugpferd::Profile::BASIC_WL,
      "DespatchAdviceReferencedDocument" => Zugpferd::Profile::BASIC_WL,
      "DefinedTradeContact"              => Zugpferd::Profile::EN16931,
      "SellerAssignedID"                 => Zugpferd::Profile::EN16931,
      "BuyerAssignedID"                  => Zugpferd::Profile::EN16931,
    }
    Zugpferd::Profile.each do |profile|
      xml = SpecHelper.full_invoice(profile).to_xml
      elements.each do |name, minimum|
        xml.includes?("<ram:#{name}>").should eq(profile.at_least?(minimum)), "#{name} in #{profile}"
      end
    end
  end
end
