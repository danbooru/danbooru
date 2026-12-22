# frozen_string_literal: true

# A concern that handles @mentions in comments and forum posts. Sends a DMail
# to mentioned users when a comment or forum post is created or edited to add
# new mentions.
module Mentionable
  extend Memoist
  extend ActiveSupport::Concern

  # The maximum number of users that can be mentioned in a single message.
  MAX_MENTIONS = 10

  # Each newly mentioned user costs one point. Points refill at this rate, up to the burst limit.
  MENTION_BURST = 20
  MENTION_RATE = 1.0 / 1.minute

  included do
    attr_accessor :skip_mention_notifications
  end

  module ClassMethods
    # options:
    # - message_field
    # - user_field
    # - title, body: The title and body of the dmail sent to mentioned users. An excerpt of the message is added to the
    #   body unless it would make the dmail invalid.
    # - visible_to: Whether a user can see the message. Users who can't see it aren't notified.
    def mentionable(options = {})
      @mentionable_options = options
      validate :validate_mention_count, :validate_mention_author, :validate_mention_rate_limit, if: :check_mentions?
      after_save :queue_mention_messages
    end

    def mentionable_option(key)
      @mentionable_options[key]
    end
  end

  # Old messages may have more mentions than the limit, so they can still be edited as long as no mentions are added.
  def validate_mention_count
    mentions = DText.new(send(mention_field)).mentions
    if mentions.size > MAX_MENTIONS && (mentions - DText.new(attribute_in_database(mention_field)).mentions).any?
      errors.add(mention_field, "can't mention more than #{MAX_MENTIONS} users")
    end
  end

  # The mention dmails say the author mentioned the user, so other people can't add mentions.
  def validate_mention_author
    return if errors.any? || CurrentUser.user.nil? || CurrentUser.id == creator_id

    if new_mentioned_users(send(mention_field), attribute_in_database(mention_field)).present?
      errors.add(:base, "You can't mention users in someone else's message")
    end
  end

  def validate_mention_rate_limit
    return if errors.any?

    if mention_rate_limited?(send(mention_field), attribute_in_database(mention_field))
      errors.add(:base, "You've mentioned too many users recently. Wait a while and try again")
    end
  end

  # Memoized because policies call `invalid?` before the record is saved, which would charge the rate limit twice.
  memoize def mention_rate_limited?(text, text_was)
    cost = new_mentioned_users(text, text_was).size
    cost > 0 && RateLimiter.limited?(action: "mentions", user: creator, cost:, rate: MENTION_RATE, burst: MENTION_BURST, minimum_points: -0.1)
  end

  def queue_mention_messages
    return if !saved_change_to_attribute?(mention_field) || skip_mention_notifications

    users = new_mentioned_users(send(mention_field), attribute_before_last_save(mention_field))
    return if users.empty?

    title = instance_exec(&self.class.mentionable_option(:title)).truncate(200)
    header = instance_exec(&self.class.mentionable_option(:body))

    users.each do |user|
      excerpt = DText.new(send(mention_field)).extract_mention("@#{user.name}")
      body = "#{header} This is an excerpt from the message:\n\n[quote]\n#{excerpt}\n[/quote]"

      # The excerpt may break the dmail's rules, like by including NSFW images or being too long.
      body = header if Dmail.new(to: user, from: User.system, title:, body:).tap(&:validate).errors[:body].present?

      Dmail.create_automated(to: user, title:, body:)
    end
  end

  # Memoized so that validating and sending the dmails only looks up the users once.
  #
  # @rbs return: Array[User] -- The users mentioned in `text` but not in `text_was`, excluding the author and users who
  #   can't see the message.
  memoize def new_mentioned_users(text, text_was)
    names = DText.new(text).mentions - DText.new(text_was).mentions
    return [] if names.empty?

    users = User.where_text_includes_lower(:name, names).where.not(id: creator_id)
    users.select { |user| instance_exec(user, &self.class.mentionable_option(:visible_to)) }
  end

  # Messages posted by DanbooruBot aren't subject to the mention limits.
  def check_mentions?
    will_save_change_to_attribute?(mention_field) && !skip_mention_notifications && creator&.name != Danbooru.config.system_user
  end

  def mention_field
    self.class.mentionable_option(:message_field)
  end
end
