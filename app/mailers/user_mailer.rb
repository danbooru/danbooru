# frozen_string_literal: true

class UserMailer < ApplicationMailer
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
