# frozen_string_literal: true

class UserMailer < ApplicationMailer
  # The changes that `account_change_notice` can tell a user about.
  ACCOUNT_CHANGES = {
    "totp_update" => "Two-factor authentication was changed",
    "totp_disable" => "Two-factor authentication was disabled",
    "api_key_create" => "An API key was created",
  }

  # The email sent when a user receives a DMail.
  def dmail_notice(dmail)
    @dmail = dmail
    @user = dmail.to
    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.notification_email}>",
      subject: "#{Danbooru.config.canonical_app_name}: #{dmail.from.name} sent you a message",
      require_verified_email: true,
    )
  end

  # The email sent when a user requests a password reset.
  def password_reset(user)
    @user = user
    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      subject: "#{Danbooru.config.app_name} password reset request",
      require_verified_email: false,
    )
  end

  # The email sent when a user changes their email address.
  def email_change_confirmation(user)
    @user = user
    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      subject: "Confirm your email address",
      require_verified_email: false,
    )
  end

  # The email sent when a user changes or resets their password.
  #
  # @rbs user: User -- The user whose password was changed.
  def password_change_notice(user)
    @user = user
    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      subject: "Your #{Danbooru.config.app_name} password was changed",
      require_verified_email: false,
    )
  end

  # The email sent when a user's 2FA is changed or disabled, or an API key is created.
  #
  # @rbs user: User -- The user whose account was changed.
  # @rbs change: String -- What changed. One of the keys in `ACCOUNT_CHANGES`.
  def account_change_notice(user, change)
    @user = user
    @change = ACCOUNT_CHANGES.fetch(change)

    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      subject: "#{@change} on your #{Danbooru.config.app_name} account",
      require_verified_email: false,
    )
  end

  # The email sent to a user's old address when their email address is changed or removed. Leaves out the new address,
  # because the old one may no longer belong to the user.
  #
  # @rbs user: User -- The user whose email address was changed.
  # @rbs encrypted_address: String -- The old address, encrypted with `encrypt_address`.
  def email_change_notice(user, encrypted_address)
    @user = user
    headers["X-Request-Id"] = params[:request_id] if params.to_h[:request_id]

    mail(
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      to: self.class.address_encryptor.decrypt_and_verify(encrypted_address),
      subject: "Your #{Danbooru.config.app_name} email address was changed",
    )
  end

  # Encrypt an email address that has to be passed to a mail job. Job arguments are logged, and shown to admins on the
  # /jobs page, who aren't allowed to see the addresses of other admins.
  #
  # @rbs address: String
  # @rbs return: String
  def self.encrypt_address(address)
    address_encryptor.encrypt_and_sign(address)
  end

  def self.address_encryptor #: ActiveSupport::MessageEncryptor
    key = Rails.application.key_generator.generate_key("user_mailer/address", ActiveSupport::MessageEncryptor.key_len)
    ActiveSupport::MessageEncryptor.new(key, serializer: JSON)
  end

  # The email sent when a user has to verify a login.
  #
  # @rbs user_event: UserEvent -- The login event that triggered this email.
  def login_verification(user_event)
    @user_event = user_event
    @user = user_event.user

    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      subject: @user.must_verify_every_login? ? "Verify your login" : "Verify login from new location",
      require_verified_email: false,
    )
  end

  # The email sent when a new user signs up with an email address.
  def welcome_user(user)
    @user = user
    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.welcome_user_email}>",
      subject: "Welcome to #{Danbooru.config.app_name}! Confirm your email address",
      require_verified_email: false,
    )
  end

  # The email sent when an admin sends a user their 2FA backup code.
  def send_backup_code(user)
    @user = user
    @backup_code = user.backup_codes.first

    mail_user(
      @user,
      from: "#{Danbooru.config.canonical_app_name} <#{Danbooru.config.account_security_email}>",
      subject: "Your account recovery code",
      require_verified_email: false,
    )
  end

  # Sends a new DMCA request to the site's DMCA address.
  def dmca_complaint
    @dmca = params[:dmca]
    headers["X-Request-Id"] = params[:request_id] if params.to_h[:request_id]

    mail(
      from: Danbooru.config.dmca_email,
      to: Danbooru.config.dmca_email,
      subject: "DMCA request ##{@dmca.id}",
    )
  end

  # Tells the submitter that their DMCA request was received. Leaves out the request's contents, because anyone can
  # submit a request with someone else's email address.
  def dmca_confirmation
    @dmca = params[:dmca]
    headers["X-Request-Id"] = params[:request_id] if params.to_h[:request_id]

    message = mail(
      from: Danbooru.config.dmca_email,
      to: @dmca.submitter_email.to_s,
      subject: "DMCA notice received",
    )
    message.perform_deliveries = @dmca.submitter_email.present? && !@dmca.submitter_email.undeliverable?
    message
  end
end
