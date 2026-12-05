module Settings
  class SMTP < Base
    self.table_name = :settings_smtp
    AUTHENTICATION_METHODS = %w[plain login cram_md5].freeze
    # How the connection to the mail server is secured:
    #   auto     - implicit TLS on port 465, otherwise STARTTLS when the server offers it
    #   starttls - always upgrade with STARTTLS (ports 25, 587, 2587)
    #   tls      - implicit TLS from the first byte, also called SMTPS or SSL (ports 465, 2465)
    CONNECTION_SECURITY_OPTIONS = %w[auto starttls tls].freeze
    IMPLICIT_TLS_PORT = 465

    setting :address, type: :string, default: ApplicationConfig["SMTP_ADDRESS"].presence
    setting :authentication, type: :string, default: ApplicationConfig["SMTP_AUTHENTICATION"].presence,
                             validates: { inclusion: AUTHENTICATION_METHODS }
    setting :connection_security, type: :string,
                                  default: ApplicationConfig["SMTP_CONNECTION_SECURITY"].presence || "auto",
                                  validates: { inclusion: CONNECTION_SECURITY_OPTIONS, allow_blank: true }
    setting :domain, type: :string, default: ApplicationConfig["SMTP_DOMAIN"].presence
    setting :password, type: :string, default: ApplicationConfig["SMTP_PASSWORD"].presence
    setting :port, type: :integer, default: ApplicationConfig["SMTP_PORT"].presence || 25
    setting :user_name, type: :string, default: ApplicationConfig["SMTP_USER_NAME"].presence
    setting :from_email_address, type: :string, default: ApplicationConfig["DEFAULT_EMAIL"].presence,
                                 validates: { email: true, allow_blank: true }
    setting :reply_to_email_address, type: :string, default: ApplicationConfig["DEFAULT_EMAIL"].presence,
                                     validates: { email: true, allow_blank: true }

    class << self
      def settings
        if provided_minimum_settings?
          custom_provider_settings
        else
          fallback_sendgrid_settings
        end
      end

      def provided_minimum_settings?
        address.present? && user_name.present? && password.present?
      end

      private

      def custom_provider_settings
        to_h.except(:connection_security).merge(connection_security_settings)
      end

      # ActionMailer's SMTP defaults turn on enable_starttls_auto, and the mail
      # gem refuses to combine that with implicit TLS, so the TLS branch must
      # switch it off. "auto" on any other port keeps the defaults untouched.
      def connection_security_settings
        case resolved_connection_security
        when "tls" then { tls: true, enable_starttls: false, enable_starttls_auto: false }
        when "starttls" then { enable_starttls: :always }
        else {}
        end
      end

      def resolved_connection_security
        security = connection_security.presence || "auto"
        return security unless security == "auto"

        "tls" if port.to_i == IMPLICIT_TLS_PORT
      end

      def fallback_sendgrid_settings
        {
          address: "smtp.sendgrid.net",
          port: 587,
          authentication: :plain,
          user_name: "apikey",
          password: ENV.fetch("SENDGRID_API_KEY", nil),
          domain: ::Settings::General.app_domain
        }
      end
    end
  end
end
