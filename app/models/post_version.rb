# frozen_string_literal: true

class PostVersion < ApplicationRecord
  # The maximum number of tags to display in a tag edit. If an edit has more than this many tags, then they will be
  # collapsed instead of showing the full list on the post versions page.
  MAX_DISPLAY_TAGS = 300

  # The maximum number of tags that can be searched for at once with `search[changed_tags]`, `search[all_changed_tags]`, or `search[any_changed_tags]`.
  MAX_CHANGED_TAGS = 100

  class SearchError < StandardError; end
  extend Memoist

  belongs_to :post
  belongs_to_updater counter_cache: "post_update_count"

  def self.enabled?
    Rails.env.test? || Danbooru.config.aws_sqs_archives_url.present?
  end

  module SearchMethods
    def changed_tags_include_all(tags)
      raise SearchError, "You can't search for more than #{MAX_CHANGED_TAGS} changed tags at once" if tags.size > MAX_CHANGED_TAGS

      conditions = tags.map do |tag|
        arel_node(:added_tags).contains(sql_array([tag])).or(arel_node(:removed_tags).contains(sql_array([tag])))
      end

      conditions.empty? ? all : where(Arel::Nodes::And.new(conditions))
    end

    def changed_tags_include_any(tags)
      raise SearchError, "You can't search for more than #{MAX_CHANGED_TAGS} changed tags at once" if tags.size > MAX_CHANGED_TAGS

      where_array_includes_any(:added_tags, tags).or(where_array_includes_any(:removed_tags, tags))
    end

    # Find versions with a tag matching the given tag, which may contain `*` wildcards.
    def tag_matches(string)
      tag = string.scan(/[^[:space:]]+/).first
      return all if tag.nil?

      where("EXISTS (SELECT 1 FROM unnest(string_to_array(post_versions.tags, ' ')) AS tag WHERE tag ILIKE ?)", tag.to_escaped_for_sql_like)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      parsed = parse_search_params!(params, changed_tags: :string, all_changed_tags: :string, any_changed_tags: :string, tag_matches: :string, updater_name: :string, uploader_name: :string)

      if parsed[:changed_tags]
        q = q.changed_tags_include_all(parsed[:changed_tags].scan(/[^[:space:]]+/))
      end

      if parsed[:all_changed_tags]
        q = q.changed_tags_include_all(parsed[:all_changed_tags].scan(/[^[:space:]]+/))
      end

      if parsed[:any_changed_tags]
        q = q.changed_tags_include_any(parsed[:any_changed_tags].scan(/[^[:space:]]+/))
      end

      if parsed[:tag_matches]
        q = q.tag_matches(parsed[:tag_matches])
      end

      if parsed[:updater_name]
        q = q.where(updater_id: User.name_to_id(parsed[:updater_name]))
      end

      if parsed[:uploader_name]
        q = q.where(post_id: Post.where(uploader_id: User.name_to_id(parsed[:uploader_name])))
      end

      if params[:is_new].to_s.truthy?
        q = q.where(version: 1)
      elsif params[:is_new].to_s.falsy?
        q = q.where("version != 1")
      end

      # Old versions' IDs and timestamps are out of order, so show a single post's history by version number.
      if params[:post_id].to_s.match?(/\A\d+\z/) && params[:order].blank?
        q.order(version: :desc, id: :desc)
      else
        q.apply_default_order(params)
      end
    end
  end

  module ArchiveServiceMethods
    extend ActiveSupport::Concern

    class_methods do
      def sqs_service
        SqsService.new(Danbooru.config.aws_sqs_archives_url)
      end

      def queue(post)
        # queue updates to sqs so that if archives goes down for whatever reason it won't
        # block post updates
        raise NotImplementedError, "Archive service is not configured" if !enabled?

        json = {
          "post_id" => post.id,
          "rating" => post.rating,
          "parent_id" => post.parent_id,
          "source" => post.source,
          "updater_id" => CurrentUser.id,
          "updated_at" => post.updated_at&.iso8601(6),
          "created_at" => post.created_at&.iso8601(6),
          "tags" => post.tag_string,
        }
        msg = "add post version\n#{json.to_json}"
        sqs_service.send_message(msg, message_group_id: "post:#{post.id}")
      end
    end
  end

  extend SearchMethods
  include ArchiveServiceMethods

  def tag_array
    tags.split
  end

  def reload(...)
    flush_cache
    super
  end

  def previous
    @previous ||= begin
      # HACK: if all the post versions for this post have already been preloaded,
      # we can use that to avoid a SQL query.
      if association(:post).loaded? && post&.association(:versions)&.loaded?
        [post.versions.sort_by(&:version).reverse.find { |v| v.version < version }]
      else
        PostVersion.where("post_id = ? and version < ?", post_id, version).order(version: :desc).limit(1).to_a
      end
    end
    @previous.first
  end

  def visible?
    post&.visible?
  end

  def self.status_fields
    {
      tags: "Tags",
      rating: "Rating",
      parent_id: "Parent",
      source: "Source",
    }
  end

  def pretty_rating
    Post::RATINGS[rating] # XXX some old post versions have nil ratings.
  end

  #: () -> Hash[Symbol, Array[String]]
  def changes
    delta = {
      added_tags: added_tags.dup,
      removed_tags: removed_tags.dup,
      obsolete_removed_tags: [],
      obsolete_added_tags: [],
      unchanged_tags: [],
    }

    return delta if post.nil?

    latest_tags = post.tag_array
    latest_tags << "rating:#{post.rating}" if post.rating.present?
    latest_tags << "parent:#{post.parent_id}" if post.parent_id.present?
    latest_tags << "source:#{post.source}" if post.source.present?

    if parent_changed
      if parent_id.present?
        delta[:added_tags] << "parent:#{parent_id}"
      end

      if previous
        delta[:removed_tags] << "parent:#{previous.parent_id}"
      end
    end

    if rating_changed
      delta[:added_tags] << "rating:#{rating}"

      if previous
        delta[:removed_tags] << "rating:#{previous.rating}"
      end
    end

    if source_changed
      if source.present?
        delta[:added_tags] << "source:#{source}"
      end

      if previous
        delta[:removed_tags] << "source:#{previous.source}"
      end
    end

    delta[:obsolete_added_tags] = delta[:added_tags] - latest_tags
    delta[:obsolete_removed_tags] = delta[:removed_tags] & latest_tags

    if previous
      delta[:unchanged_tags] = tag_array & previous.tag_array
    else
      delta[:unchanged_tags] = []
    end

    delta
  end

  def added_tags_with_fields
    changes[:added_tags].join(" ")
  end

  def removed_tags_with_fields
    changes[:removed_tags].join(" ")
  end

  def obsolete_added_tags
    changes[:obsolete_added_tags].join(" ")
  end

  def obsolete_removed_tags
    changes[:obsolete_removed_tags].join(" ")
  end

  def unchanged_tags
    changes[:unchanged_tags].join(" ")
  end

  # Undo this version's changes to the post. If the post can't be saved, its validation errors are copied to this version.
  def undo!
    added = changes[:added_tags] - changes[:obsolete_added_tags]
    removed = changes[:removed_tags] - changes[:obsolete_removed_tags]

    added.each do |tag|
      case tag
      when /^source:/
        post.source = ""
      when /^parent:/
        post.parent_id = nil
      else
        escaped_tag = Regexp.escape(tag)
        post.tag_string = post.tag_string.sub(/(?:\A| )#{escaped_tag}(?:\Z| )/, " ").strip
      end
    end
    removed.each do |tag|
      if tag =~ /^source:(.+)$/
        post.source = $1.to_s
      else
        post.tag_string = "#{post.tag_string} #{tag}".strip
      end
    end

    post.save!
  rescue ActiveRecord::RecordInvalid
    errors.merge!(post.errors)
  end

  def self.available_includes
    [:updater, :post]
  end

  # Include rating, parent, and source changes in the added and removed tags in the API.
  def read_attribute_for_serialization(name)
    case name.to_s
    when "added_tags", "removed_tags"
      changes[name.to_sym]
    else
      super
    end
  end

  memoize :previous, :tag_array, :changes, :added_tags_with_fields, :removed_tags_with_fields, :obsolete_removed_tags, :obsolete_added_tags, :unchanged_tags
end
