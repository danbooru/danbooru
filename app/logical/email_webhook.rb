# frozen_string_literal: true

# Handles delivery, bounce, and spam complaint notifications from email providers, sent to
# /webhooks/receive?source=<provider>.
#
# Every event is counted in the rails_email_events_total metric. A hard bounce marks the address as undeliverable,
# which stops all emails to it until the user changes it, and a spam complaint turns off the user's email
# notifications. Soft bounces, like full mailboxes, don't change anything, since they don't mean the address is bad.
# To add a provider, add a method that turns its payload into events.
#
# @see WebhooksController#receive
class EmailWebhook
  class InvalidBodyError < StandardError; end

  # @param provider [Symbol] The email provider that sent the webhook, :sparkpost.
  # @param body [Object] The parsed JSON request body.
  # @raise [InvalidBodyError] If the body isn't in the provider's format.
  def self.process!(provider, body)
    events = case provider
    in :sparkpost
      sparkpost_events(body)
    end
    raise InvalidBodyError, "Invalid #{provider} webhook body" if events.nil?

    events.each do |event|
      # Mailer names are action names like "dmail_notice". Anything else, or a missing mailer, is counted as "other", to
      # keep bad values out of the metric's labels.
      mailer = event[:mailer].to_s.match?(/\A[a-z0-9_]{1,50}\z/) ? event[:mailer] : "other"
      ApplicationMetrics[:rails_email_events_total][provider: provider.to_s, type: event[:type].to_s, mailer: mailer].increment
      next unless event[:type].in?(%i[hard_bounce spam_complaint])

      # Match the address itself, not the normalized one, so a bounce for foo-x@yahoo.com doesn't affect foo@yahoo.com.
      email_address = EmailAddress.find_by("lower(email_addresses.address) = lower(?)", event[:address])
      next if email_address.nil?

      case event[:type]
      in :hard_bounce
        email_address.update!(is_deliverable: false)
      in :spam_complaint
        email_address.user.update!(receive_email_notifications: false)
      end
    rescue ActiveRecord::RecordInvalid => e
      # Carry on with the rest of the batch, so the provider doesn't retry it forever.
      DanbooruLogger.log(e)
    end
  end

  # @param body [Object] An array of events like this:
  #   [{ "msys": { "message_event": { "type": "bounce", "bounce_class": "10", "rcpt_to": "foo@example.com", "campaign_id": "dmail_notice", ... } } }]
  # @return [Array<Hash>, nil] Events like `{ type: :hard_bounce, address: "foo@example.com", mailer: "dmail_notice" }`,
  #   or nil if the body isn't a batch of events. The campaign ID is the mailer when it's set with the `mail_headers`
  #   option, as described in danbooru_default_config.rb.
  # @see https://support.sparkpost.com/docs/tech-resources/webhook-event-reference
  def self.sparkpost_events(body)
    return nil unless body.is_a?(Array)

    body.filter_map do |event|
      msys = event["msys"] if event.is_a?(Hash)
      event = msys["message_event"] if msys.is_a?(Hash)
      next unless event.is_a?(Hash) && event["rcpt_to"].is_a?(String)

      # Bounce classes 10 and 30 are Invalid Recipient and Generic Bounce: No RCPT. Admin Failure (25) counts as soft
      # because it also covers failures on SparkPost's side, like hitting the account's sending limit.
      # https://support.sparkpost.com/docs/deliverability/bounce-classification-codes
      case event["type"]
      in "injection" then type = :sent
      in "delivery" then type = :delivered
      in "delay" then type = :delayed
      in "bounce" | "out_of_band" if event["bounce_class"].in?(%w[10 30]) then type = :hard_bounce
      in "bounce" | "out_of_band" then type = :soft_bounce
      in "spam_complaint" then type = :spam_complaint
      in "policy_rejection" | "generation_failure" | "generation_rejection" then type = :rejected
      else next
      end

      { type: type, address: event["rcpt_to"], mailer: event["campaign_id"] }
    end
  end
  private_class_method :sparkpost_events
end
