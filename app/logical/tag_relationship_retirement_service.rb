# frozen_string_literal: true

# Removes inactive aliases and implications. 'Inactive' means aliases to empty
# tags, implications from empty tags, and gentag and artist aliases that
# haven't had any new posts in the last two years.
#
# Runs weekly. Posts a message to the forum when aliases or implications are
# retired.
#
# @see config/initializers/good_job.rb
module TagRelationshipRetirementService
  module_function

  THRESHOLD = 2.years

  FORUM_TOPIC_TITLE = "Retired tag aliases & implications"
  FORUM_TOPIC_BODY = "This topic deals with tag relationships created two or more years ago that have not been used since. They will be retired. This topic will be updated as an automated system retires expired relationships."

  def forum_topic
    topic = ForumTopic.where(title: FORUM_TOPIC_TITLE).first

    if topic.nil?
      topic = ForumTopic.create!(creator: User.system, title: FORUM_TOPIC_TITLE, category: "Tags")
      ForumPost.create!(creator: User.system, body: FORUM_TOPIC_BODY, topic: topic)
    end

    topic
  end

  def find_and_retire!
    messages = [] #: Array[String]

    inactive_relationships.each do |rel|
      rel.update!(status: "retired")
      messages << "The #{rel.relationship} [[#{rel.antecedent_name}]] -> [[#{rel.consequent_name}]] has been retired."
    end

    updater = ForumUpdater.new(forum_topic)
    return if messages.empty?

    # Split the list into posts that fit in the max length. Each line break is saved as "\r\n", so count it as 2 characters.
    lines_per_post = ForumPost::MAX_BODY_LENGTH / (messages.map(&:length).max + 2)
    messages.sort.each_slice(lines_per_post) do |lines|
      updater.update(lines.join("\n"))
    end
  end

  def inactive_relationships
    (inactive_gentag_aliases + inactive_artist_aliases + inactive_implications).uniq
  end

  def inactive_implications
    TagImplication.active.empty
  end

  def inactive_gentag_aliases
    aliases = TagAlias.general.active.where(created_at: ...THRESHOLD.ago)
    aliases = aliases.reject do |tag_alias|
      tag_alias.consequent_tag.posts.exists?(["created_at > ?", THRESHOLD.ago])
    end

    aliases += TagAlias.active.empty
    aliases
  end

  def inactive_artist_aliases
    TagAlias.active.artist.where(created_at: ...THRESHOLD.ago)
  end
end
