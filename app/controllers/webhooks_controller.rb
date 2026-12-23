# frozen_string_literal: true

class WebhooksController < ApplicationController
  skip_forgery_protection only: [:receive]
  anonymous_only only: [:receive] # Webhooks use HTTP Basic auth for their own password, not for API keys.

  def receive
    skip_authorization

    case params[:source]
    in "sparkpost" if Danbooru.config.email_webhook_password.present?
      receive_email_webhook(:sparkpost)
    in _ # Payment webhooks aren't enabled, so every request is rejected.
      head 400
    end
  end

  private

  # @rbs provider: Symbol -- The email provider that sent the webhook. See EmailWebhook.process!.
  def receive_email_webhook(provider)
    authenticated = authenticate_with_http_basic do |_username, password|
      ActiveSupport::SecurityUtils.secure_compare(password.to_s, Danbooru.config.email_webhook_password)
    end
    return head 401 unless authenticated

    EmailWebhook.process!(provider, JSON.parse(request.raw_post.to_s))
    head 200
  rescue JSON::ParserError, EmailWebhook::InvalidBodyError
    head 400
  end
end
