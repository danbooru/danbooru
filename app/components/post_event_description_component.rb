# frozen_string_literal: true

# A sentence describing something that happened to a post, like "post #1234 was flagged by bkub (bad anatomy)."
class PostEventDescriptionComponent < ApplicationComponent
  ACTIONS = {
    "Post" => "was uploaded",
    "PostAppeal" => "was appealed",
    "PostApproval" => "was approved",
    "PostDisapproval" => "was disapproved",
    "PostFlag" => "was flagged",
    "PostReplacement" => "was replaced",
  }.freeze

  MOD_ACTIONS = {
    "post_ban" => "was banned",
    "post_unban" => "was unbanned",
    "post_delete" => "was deleted",
    "post_undelete" => "was undeleted",
    "post_regenerate" => "had its thumbnails regenerated",
    "post_regenerate_iqdb" => "was reindexed in IQDB",
    "post_rating_lock_create" => "was rating locked",
    "post_rating_lock_delete" => "was rating unlocked",
    "post_note_lock_create" => "was note locked",
    "post_note_lock_delete" => "was note unlocked",
  }.freeze

  attr_reader :event, :current_user, :dtext_references

  delegate :model, :post, :creator, to: :event
  delegate :link_to_media_asset, to: :helpers

  # @rbs event: PostEvent -- The event to describe.
  # @rbs current_user: User -- The user viewing the event.
  # @rbs dtext_references: Hash[Symbol, Hash[untyped, untyped]] -- The records linked to by the event's DText.
  # @rbs return: void
  def initialize(event:, current_user:, dtext_references: DText.preprocess(event.dtext.to_s))
    super
    @event = event
    @current_user = current_user
    @dtext_references = dtext_references
  end

  # What happened to the post. Nil for mod actions that are described by their own text instead.
  def action #: String?
    if event.model_type == "ModAction"
      MOD_ACTIONS[model.category]
    else
      ACTIONS[event.model_type]
    end
  end

  # The sentence without the period, like "post #1234 was flagged by bkub (bad anatomy)".
  def sentence #: String
    parts = [link_to(post.dtext_shortlink, post), action]

    if policy(event).can_see_creator?
      parts += ["by", link_to_user(creator)]
    end

    if reasons.present?
      parts << safe_join(["(", tag.span(safe_join(reasons, ": "), class: "prose"), ")"])
    end

    safe_join(parts, " ")
  end

  # Why the post was flagged, appealed, or disapproved, like ["poor quality", "bad anatomy"].
  def reasons #: Array[String]
    case event.model_type
    when "PostFlag", "PostAppeal"
      [formatted_dtext].compact_blank
    when "PostDisapproval"
      [model.reason.titleize.downcase, formatted_dtext].compact_blank
    else
      []
    end
  end

  def formatted_dtext #: String?
    if event.dtext.present?
      @formatted_dtext ||= format_text(event.dtext, inline: true, strip_trailing_period: true, references: dtext_references)
    end
  end

  # A replacement's source. Sources that aren't links are shortened, like "file://C:\Users\...1234567890.jpg".
  #: (String url) -> String?
  def replacement_source(url)
    parsed_url = Source::URL.parse(url) if url.match?(%r{\A[hH][tT][tT][pP][sS]?://})

    if parsed_url.present?
      external_link_to(url, external_site_icon(parsed_url.site_name, title: url, class: "h-4"))
    elsif url.present?
      safe_join([tag.span(url.truncate(30, omission: "...#{url.last(15)}"), title: url), ","])
    end
  end

  # A replacement's old or new file. Old replacements may be missing the media asset or the file's details.
  #: (MediaAsset? media_asset, file_size: Integer?, file_ext: String?, width: Integer?, height: Integer?, md5: String?) -> String
  def replacement_file(media_asset, file_size:, file_ext:, width:, height:, md5:)
    if media_asset.present?
      link_to_media_asset(media_asset)
    elsif file_size && file_ext && width && height
      "#{file_size.to_fs(:human_size, precision: 4)} .#{file_ext} (#{width}x#{height})"
    elsif md5.present? && policy(model).can_see_md5?
      md5
    else
      tag.i("unknown file")
    end
  end
end
