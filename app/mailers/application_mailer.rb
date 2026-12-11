# frozen_string_literal: true

# The base class for emails sent by Danbooru.
#
# @see https://guides.rubyonrails.org/action_mailer_basics.html
# @see app/logical/email_interceptor.rb
class ApplicationMailer < ActionMailer::Base
  helper :application
  helper :users
  include UsersHelper

  default from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.contact_email}>", content_type: "text/html"
  default "Message-ID": -> { "<#{SecureRandom.uuid}@#{Danbooru.config.email_domain}>" }
  default "X-Danbooru-Mailer": -> { action_name }

  after_action :add_configured_headers

  def mail_user(user, require_verified_email:, **options)
    # https://www.rfc-editor.org/rfc/rfc8058#section-3.1
    #
    # A mail receiver can do a one-click unsubscription by performing an HTTPS POST to the HTTPS URI in the
    # List-Unsubscribe header. It sends the key/value pair in the List-Unsubscribe-Post header as the request body.
    # The List-Unsubscribe-Post header MUST contain the single key/value pair "List-Unsubscribe=One-Click".
    headers["List-Unsubscribe"] = "<#{disable_email_notifications_url(user)}>"
    headers["List-Unsubscribe-Post"] = "List-Unsubscribe=One-Click"

    headers["X-Danbooru-User"] = "#{user.name} <#{user_url(user)}>"
    headers["X-Request-Id"] = params[:request_id] if params.to_h[:request_id]

    headers(params.to_h[:headers].to_h)

    message = mail(to: user.email_address&.address, **options)
    message.perform_deliveries = user.can_receive_email?(require_verified_email: require_verified_email)
    message
  end

  def self.with_request(request, **params)
    return with(params) if request.nil?

    with(request_id: request.request_id.to_s, **params)
  end

  private

  # Add the headers from the `mail_headers` config option, one per line, replacing any existing header of the same name:
  #
  #   X-Mail-Tag: %{mailer}
  #   X-Provider-Options: {"campaign_id": "%{mailer}"}
  def add_configured_headers
    Danbooru.config.mail_headers.to_s.each_line do |line|
      next if line.blank?

      # A header name is printable ASCII except spaces and colons (RFC 5322 section 2.2).
      name, value = line.strip.match(/\A([!-9;-~]+):(.*)\z/)&.captures

      if name.nil?
        DanbooruLogger.info("Skipping malformed line in mail_headers config: #{line.strip}")
        next
      end

      headers[name] = nil
      headers[name] = value.strip.gsub("%{mailer}", action_name)
    end
  end
end
