# frozen_string_literal: true

# A sentence describing something a user did, like "bkub flagged post #1234 (bad anatomy)."
class UserActionDescriptionComponent < ApplicationComponent
  attr_reader :user_action, :current_user, :dtext_references

  delegate :model, :user, to: :user_action
  delegate :link_to_wiki, :link_to_search, to: :helpers

  # @rbs user_action: UserAction -- The action to describe.
  # @rbs current_user: User -- The user viewing the action.
  # @rbs dtext_references: Hash[Symbol, Hash[untyped, untyped]] -- The records linked to by the action's DText.
  # @rbs return: void
  def initialize(user_action:, current_user:, dtext_references: DText.preprocess(user_action.dtext.to_s))
    super
    @user_action = user_action
    @current_user = current_user
    @dtext_references = dtext_references
  end

  #: (Post post) -> String
  def link_to_post(post)
    link_to(post.dtext_shortlink, post)
  end

  # The topic's title, without a trailing period so it can go at the end of a sentence.
  #: (ForumTopic topic) -> String
  def topic_title(topic)
    topic.title.strip.sub(/(?<=[^.])\.\z/, "")
  end

  def formatted_dtext #: String?
    if user_action.dtext.present?
      tag.span(format_text(user_action.dtext, inline: true, strip_trailing_period: true, references: dtext_references), class: "prose")
    end
  end

  # Why the user disapproved the post, like "poor quality: bad anatomy".
  def disapproval_reason #: String
    safe_join([model.reason.titleize.downcase, formatted_dtext].compact, ": ")
  end

  def ban_length #: String
    if model.forever?
      "banned forever"
    else
      "banned for #{model.humanized_duration}"
    end
  end

  #: (PostVote | CommentVote vote) -> String
  def vote_verb(vote)
    if vote.is_positive?
      "upvoted"
    else
      "downvoted"
    end
  end

  def favgroup_visibility #: String
    if model.is_public?
      "public"
    else
      "private"
    end
  end
end
