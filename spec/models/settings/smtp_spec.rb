require "rails_helper"

RSpec.describe Settings::SMTP do
  let(:key) { "something" }

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:fetch).with("SENDGRID_API_KEY", nil).and_return(key)
  end

  after do
    described_class.clear_cache
  end

  describe "::settings" do
    it "use falback sendgrid settings if address is not provided" do
      domain = "test.com"
      allow(Settings::General).to receive(:app_domain).and_return(domain)

      expect(described_class.settings).to eq({
                                               address: "smtp.sendgrid.net",
                                               port: 587,
                                               authentication: :plain,
                                               user_name: "apikey",
                                               password: key,
                                               domain: domain
                                             })
    end

    it "uses Settings::SMTP config if address is provided" do
      from_email_address = "hello@forem.com"
      reply_to_email_address = "reply@forem.com"

      described_class.address = "smtp.google.com"
      described_class.port = 25
      described_class.authentication = "plain"
      described_class.user_name = "username"
      described_class.password = "password"
      described_class.domain = "forem.local"
      described_class.reply_to_email_address = reply_to_email_address
      described_class.from_email_address = from_email_address

      expect(described_class.settings).to eq({
                                               address: "smtp.google.com",
                                               port: 25,
                                               authentication: "plain",
                                               user_name: "username",
                                               password: "password",
                                               domain: "forem.local",
                                               reply_to_email_address: reply_to_email_address,
                                               from_email_address: from_email_address
                                             })
    end

    context "with connection security" do
      before do
        described_class.address = "smtp.example.com"
        described_class.user_name = "username"
        described_class.password = "password"
      end

      it "keeps the STARTTLS defaults on port 587 when set to auto" do
        described_class.port = 587

        expect(described_class.settings).not_to include(:tls, :enable_starttls, :enable_starttls_auto,
                                                        :connection_security)
      end

      it "uses implicit TLS on port 465 when set to auto" do
        described_class.port = 465

        expect(described_class.settings).to include(tls: true, enable_starttls: false, enable_starttls_auto: false)
      end

      it "uses implicit TLS on any port when set to tls" do
        described_class.port = 2465
        described_class.connection_security = "tls"

        expect(described_class.settings).to include(tls: true, enable_starttls: false, enable_starttls_auto: false)
      end

      it "requires STARTTLS when set to starttls, even on port 465" do
        described_class.port = 465
        described_class.connection_security = "starttls"

        expect(described_class.settings).to include(enable_starttls: :always)
        expect(described_class.settings).not_to include(:tls)
      end

      it "falls back to auto when the setting is cleared" do
        described_class.port = 465
        described_class.set_connection_security(nil)

        expect(described_class.connection_security).to eq("auto")
        expect(described_class.settings).to include(tls: true)
      end

      it "rejects values that are not an option" do
        expect { described_class.connection_security = "ssl3" }.to raise_error(ActiveRecord::RecordInvalid)
      end

      it "builds an SMTP session the mail gem accepts with ActionMailer's defaults", :aggregate_failures do
        described_class.port = 465
        settings = ActionMailer::Base.smtp_settings.merge(described_class.settings)
        smtp = Mail::SMTP.new(settings).__send__(:build_smtp_session)

        expect(smtp.tls?).to be true
        expect(smtp.starttls?).to be false
      end

      it "builds a STARTTLS session for port 587 with ActionMailer's defaults", :aggregate_failures do
        described_class.port = 587
        settings = ActionMailer::Base.smtp_settings.merge(described_class.settings)
        smtp = Mail::SMTP.new(settings).__send__(:build_smtp_session)

        expect(smtp.tls?).to be false
        expect(smtp.starttls_auto?).to be true
      end
    end
  end
  # rubocop:enable RSpec/ExampleLength

  describe "::provided_minimum_settings?" do
    it "returns true if addess, user_name, and password are provided" do
      described_class.address = "smtp.google.com"
      described_class.user_name = "username"
      described_class.password = "password"

      expect(described_class.provided_minimum_settings?).to be true
    end

    it "returns false if one of addess, user_name, or password is missing" do
      described_class.address = "smtp.google.com"

      expect(described_class.provided_minimum_settings?).to be false
    end
  end
end
