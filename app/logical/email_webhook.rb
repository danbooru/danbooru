# frozen_string_literal: true

# Handles bounce and spam complaint notifications from email providers, sent to /webhooks/receive?source=<provider>.
#
# A hard bounce marks the address as undeliverable, which stops all emails to it until the user changes it, and a
# spam complaint turns off the user's email notifications. Soft bounces, like full mailboxes, are ignored, since they
# don't mean the address is bad. To add a provider, add a method that turns its payload into events.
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
      normalized_address = Danbooru::EmailAddress.parse(event[:address])&.canonicalized_address&.to_s
      email_address = EmailAddress.find_by(normalized_address: normalized_address) if normalized_address.present?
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
  #   [{ "msys": { "message_event": { "type": "bounce", "bounce_class": "10", "rcpt_to": "foo@example.com", ... } } }]
  # @return [Array<Hash>, nil] Events like `{ type: :hard_bounce, address: "foo@example.com" }`, or nil if the body
  #   isn't a batch of events.
  # @see https://support.sparkpost.com/docs/tech-resources/webhook-event-reference
  def self.sparkpost_events(body)
    return nil unless body.is_a?(Array)

    body.filter_map do |event|
      msys = event["msys"] if event.is_a?(Hash)
      event = msys["message_event"] if msys.is_a?(Hash)
      next unless event.is_a?(Hash) && event["rcpt_to"].is_a?(String)

      # Bounce classes 10 and 30 are Invalid Recipient and Generic Bounce: No RCPT. Admin Failure (25) is left out
      # because it also covers failures on SparkPost's side, like hitting the account's sending limit.
      # https://support.sparkpost.com/docs/deliverability/bounce-classification-codes
      if event["type"].in?(%w[bounce out_of_band]) && event["bounce_class"].in?(%w[10 30])
        { type: :hard_bounce, address: event["rcpt_to"] }
      elsif event["type"] == "spam_complaint"
        { type: :spam_complaint, address: event["rcpt_to"] }
      end
    end
  end
  private_class_method :sparkpost_events
end
