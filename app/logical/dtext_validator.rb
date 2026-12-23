# frozen_string_literal: true

# A custom validator that limits what a DText attribute can contain, like the number of lines, embeds, emojis, links,
# or mentions. Usually set through the options of `dtext_attribute` and `has_dtext_links`, or by `mentionable`.
#
# @example
#   validates :body, dtext: { max_embeds: 5, max_links: 1_000 }
#
# @see https://guides.rubyonrails.org/active_record_validations.html#custom-validators
class DtextValidator < ActiveModel::EachValidator
  attr_reader :max_lines, :max_embeds, :max_tag_request_embeds, :max_video_size, :max_large_emojis, :max_small_emojis, :sfw_only, :max_links, :max_forum_links, :max_mentions

  def initialize(options)
    super
    @max_lines = options[:max_lines]
    @max_embeds = options[:max_embeds]
    @max_tag_request_embeds = options[:max_tag_request_embeds]
    @max_video_size = options[:max_video_size]
    @max_large_emojis = options[:max_large_emojis]
    @max_small_emojis = options[:max_small_emojis]
    @sfw_only = options[:sfw_only]
    @max_links = options[:max_links]
    @max_forum_links = options[:max_forum_links]
    @max_mentions = options[:max_mentions]
  end

  # @rbs model: ApplicationRecord -- The comment, forum post, or other model being validated.
  # @rbs attribute: Symbol -- The name of the attribute being validated (e.g., :body).
  # @param _value [String] The value of the attribute being validated.
  def validate_each(model, attribute, _value)
    validate_embeds(model, attribute)
    validate_links_and_mentions(model, attribute)
  end

  private

  def validate_embeds(model, attribute)
    dtext = model.send("dtext_#{attribute}")

    if max_lines.present? && !model.try(:updater)&.is_system? && dtext.more_lines_than?(max_lines)
      model.errors.add(attribute, "can't be more than #{max_lines} lines long")
    end

    if max_large_emojis.present? && dtext.block_emoji_names.count > max_large_emojis
      model.errors.add(attribute, "can't include more than #{max_large_emojis} #{"sticker".pluralize(max_large_emojis)}")
    end

    if max_small_emojis.present? && dtext.inline_emoji_names.count > max_small_emojis
      model.errors.add(attribute, "can't include more than #{max_small_emojis} #{"emoji".pluralize(max_small_emojis)}")
    end

    if max_tag_request_embeds.present? && dtext.embedded_tag_requests.count > max_tag_request_embeds
      model.errors.add(attribute, "can't include more than #{max_tag_request_embeds} [bur], [ta], or [ti] #{"embed".pluralize(max_tag_request_embeds)}")
    end

    if max_embeds.present? && dtext.embedded_media.count > max_embeds
      model.errors.add(attribute, "can't include more than #{max_embeds} #{"image".pluralize(max_embeds)}")
      return # don't check the actual images if the user included too many images
    end

    if max_video_size.present? && dtext.embedded_posts.any? { |post| post.is_video? && post.file_size > max_video_size }
      model.errors.add(attribute, "can't include videos larger than #{max_video_size.to_fs(:human_size)}")
    end

    if max_video_size.present? && dtext.embedded_media_assets.any? { |asset| asset.is_video? && asset.file_size > max_video_size }
      model.errors.add(attribute, "can't include videos larger than #{max_video_size.to_fs(:human_size)}")
    end

    if sfw_only && dtext.embedded_posts.any?(&:is_nsfw?)
      model.errors.add(attribute, "can't include NSFW images")
    end

    if sfw_only && dtext.embedded_media_assets.any?(&:is_ai_nsfw?)
      model.errors.add(attribute, "can't include NSFW images")
    end
  end

  def validate_links_and_mentions(model, attribute)
    # Don't parse the links or mentions in text that is already invalid, because it's slow for huge text.
    return if model.errors.include?(attribute)

    dtext = model.send("dtext_#{attribute}")
    dtext_was = model.send("dtext_#{attribute}_was")

    # Only check text that adds new links or mentions, so old text over these limits can still be edited.
    if max_links.present? && dtext.links.size > max_links && (dtext.links - dtext_was.links).present?
      model.errors.add(attribute, "can't include more than #{max_links} links")
    end

    if max_forum_links.present? && forum_links(dtext).size > max_forum_links && (forum_links(dtext) - forum_links(dtext_was)).present?
      model.errors.add(attribute, "can't include more than #{max_forum_links} links to forum posts or topics")
    end

    if max_links.present? && long_links(dtext).present? && (long_links(dtext) - long_links(dtext_was)).present?
      model.errors.add(attribute, "can't include links longer than #{DtextLink::MAX_LINK_LENGTH} bytes")
    end

    if max_mentions.present? && dtext.mentions.size > max_mentions && (dtext.mentions - dtext_was.mentions).present?
      model.errors.add(attribute, "can't mention more than #{max_mentions} users")
    end
  end

  def long_links(dtext)
    dtext.links.select { |_type, target| target.bytesize > DtextLink::MAX_LINK_LENGTH }
  end

  def forum_links(dtext)
    dtext.linked_forum_post_ids.map { [:post, it] } + dtext.linked_forum_topic_ids.map { [:topic, it] }
  end
end
