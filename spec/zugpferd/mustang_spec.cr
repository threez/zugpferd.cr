require "../spec_helper"
require "../../src/zugpferd/pdf"

# Integration tests that shell out to the Mustang CLI validator.
# Set MUSTANG_JAR=/path/to/Mustang-CLI-X.Y.Z.jar to enable.
# Run via: make test-integration
describe "Mustang external validation" do
  describe "generated invoices with all optional fields" do
    Zugpferd::Profile.each do |profile|
      it "#{profile} invoice passes Mustang validation" do
        pending! "MUSTANG_JAR not set or java not available" unless MustangValidator.available?
        result = MustangValidator.validate(SpecHelper.full_invoice(profile).to_xml)
        result.errors.each { |err| fail err } unless result.valid
        result.valid.should be_true
      end
    end
  end

  describe "generated invoices" do
    Zugpferd::Profile.each do |profile|
      next if profile == Zugpferd::Profile::XRECHNUNG # no minimal fixture yet
      it "#{profile} minimal invoice passes Mustang validation" do
        pending! "MUSTANG_JAR not set or java not available" unless MustangValidator.available?
        xml = SpecHelper.minimal_invoice(profile).to_xml
        result = MustangValidator.validate(xml)
        result.errors.each { |e| fail e } unless result.valid
        result.valid.should be_true
      end
    end
  end

  {% if LibHaru.has_constant?("OutputIntent") %}
    describe "PDF/A-3b embedding" do
      it "EN16931 invoice embedded in PDF passes Mustang validation" do
        pending! "MUSTANG_JAR not set or java not available" unless MustangValidator.available?
        xml = SpecHelper.minimal_invoice(Zugpferd::Profile::EN16931).to_xml
        tmp = File.tempfile("zugferd-mustang", ".pdf")
        begin
          Zugpferd::PdfEmbed.create(xml, tmp.path, &.add_page)
          result = MustangValidator.validate_pdf(File.read(tmp.path))
          result.errors.each { |err| fail err } unless result.valid
          result.valid.should be_true
        ensure
          tmp.delete
        end
      end
    end
  {% end %}

  describe "fixture files" do
    {% for profile_dir in ["minimum", "basic_wl", "basic", "en16931", "extended"] %}
      SpecHelper.fixture_files({{ profile_dir }}).each do |path|
        it "fixture #{File.basename(path)} (#{{{ profile_dir }}}) passes Mustang validation" do
          pending! "MUSTANG_JAR not set or java not available" unless MustangValidator.available?
          result = MustangValidator.validate(File.read(path))
          result.errors.each { |e| fail e } unless result.valid
          result.valid.should be_true
        end
      end
    {% end %}
  end
end
