# frozen_string_literal: true

class Post < ApplicationRecord
  # The maximum number of tags a post can have.
  MAX_TAG_COUNT = 1250

  # The maximum number of metatags that run after saving, like `pool:` or `favgroup:`, in one edit. Each one runs its own queries.
  MAX_METATAGS = 100

  # The maximum number of new tags that can be created by a single user. Default is 20 tags per minute.
  MAX_NEW_TAGS = 20
  MAX_NEW_TAGS_INTERVAL = 1.minute

  # The maximum number of tags that can be added or removed by a user per minute. Default is 100 tags per minute.
  # Builders and the uploader aren't subject to this restriction.
  MAX_CHANGED_TAGS = 100
  MAX_CHANGED_TAGS_INTERVAL = 1.minute

  # The maximum number of levels in a parent-child hierarchy. By default, a parent-child hierarchy can be no more than 4
  # levels deep. That is, a post can have children, grandchildren, and great-grandchildren, but no great-great-grandchildren.
  MAX_PARENT_DEPTH = 4

  # The maximum number of child posts that a parent post may have.
  MAX_CHILD_POSTS = 30

  # Tags to copy when copying notes.
  NOTE_COPY_TAGS = %w[translated partially_translated check_translation translation_request reverse_translation
                      annotated partially_annotated check_annotation annotation_request]

  RESTRICTED_TAGS_REGEX = /(?:^| )(?:#{Danbooru.config.restricted_tags.join("|")})(?:$| )/o

  RATINGS = {
    g: "General",
    s: "Sensitive",
    q: "Questionable",
    e: "Explicit",
  }.with_indifferent_access

  RATING_ALIASES = {
    safe: ["s"],
    nsfw: ["q", "e"],
    sfw: ["g", "s"],
  }.with_indifferent_access

  has_bit_flags %w[has_embedded_notes _unused_has_cropped _unused_is_taken_down]

  normalizes :source, with: ->(source) { Post.normalize_source(source) }, apply_to_nil: true
  before_validation :validate_media_asset_is_active, on: :create
  before_validation :merge_old_changes
  before_validation :apply_pre_metatags
  before_validation :validate_new_tags
  before_validation :normalize_tags
  validate :uploader_is_not_limited, on: :create
  validate :post_is_not_allowed, on: :create
  validate :validate_parent_metatags
  validate :validate_parent_id
  validate :validate_parent_swap_permission
  validate :validate_no_parent_cycles
  validate :validate_parent_depth
  validate :validate_child_count
  validate :validate_changed_tags
  validate :validate_tag_count
  validate :validate_metatag_count
  validates :md5, uniqueness: { message: ->(post, _data) { "Duplicate of post ##{Post.find_by_md5(post.md5).id}" }}, on: :create
  validates :rating, presence: { message: "not selected" }
  validates :rating, inclusion: { in: RATINGS.keys, message: "must be #{RATINGS.keys.map(&:upcase).to_sentence(last_word_connector: ", or ")}" }, if: -> { rating.present? }
  validates :source, length: { maximum: 1200 }
  validates :parent, presence: { message: "post does not exist" }, if: -> { parent_id.present? && parent_id_changed? }
  before_save :parse_pixiv_id
  before_save :added_tags_are_valid
  before_save :removed_tags_are_valid
  before_save :has_artist_tag
  before_save :has_copyright_tag
  before_save :has_enough_tags
  before_save :update_tag_post_counts
  before_save :update_tag_category_counts
  before_create :remove_blank_artist_commentary
  before_create :autoban
  after_save :create_version
  after_save :update_parent_on_save
  after_save :update_media_asset_privacy, if: -> { saved_change_to_is_banned? || saved_change_to_md5? }
  after_save :apply_post_metatags
  after_create_commit :update_iqdb

  belongs_to :approver, class_name: "User", optional: true
  belongs_to :uploader, class_name: "User", counter_cache: "post_upload_count"
  belongs_to :parent, class_name: "Post", optional: true, autosave: true
  has_one :media_asset, -> { active }, foreign_key: :md5, primary_key: :md5, inverse_of: :post
  has_one :media_metadata, through: :media_asset
  has_one :artist_commentary, dependent: :destroy
  has_one :vote_by_current_user, -> { active.where(user_id: CurrentUser.id) }, class_name: "PostVote" # XXX using current user here is wrong
  has_many :flags, class_name: "PostFlag", dependent: :destroy
  has_many :appeals, class_name: "PostAppeal", dependent: :destroy
  has_many :votes, class_name: "PostVote", dependent: :destroy
  has_many :notes, dependent: :destroy
  has_many :comments, dependent: :destroy
  has_many :children, -> { order("posts.id") }, class_name: "Post", foreign_key: "parent_id"
  has_many :approvals, class_name: "PostApproval", dependent: :destroy
  has_many :disapprovals, class_name: "PostDisapproval", dependent: :destroy
  has_many :favorites, dependent: :destroy
  has_many :replacements, class_name: "PostReplacement", dependent: :destroy
  has_many :ai_tags, through: :media_asset
  has_many :events, class_name: "PostEvent"
  has_many :mod_actions, as: :subject, dependent: :destroy
  has_many :reactions, as: :model, dependent: :destroy, class_name: "Reaction"
  has_many :dtext_links, -> { embedded_post }, foreign_key: :link_target
  has_many :embedding_wiki_pages, through: :dtext_links, source: :model, source_type: "WikiPage"

  attr_accessor :old_tag_string, :old_parent_id, :old_source, :old_rating, :post_edit

  # XXX The status column is being backfilled and isn't used yet. It replaces is_pending, is_flagged, and is_deleted.
  enum :status, {
    active: 0,
    pending: 1,
    flagged: 2,
    appealed: 3,
    deleted: 4,
  }, scopes: false, instance_methods: false

  scope :pending, -> { where(is_pending: true) }
  scope :flagged, -> { where(is_flagged: true) }
  scope :banned, -> { where(is_banned: true) }
  scope :deleted, -> { where(is_deleted: true) }
  scope :undeleted, -> { where(is_deleted: false) }
  scope :active, -> { where(is_pending: false, is_deleted: false, is_flagged: false) }
  scope :appealed, -> { where(id: PostAppeal.pending.select(:post_id)) }
  scope :in_modqueue, -> { where_union_all(pending, flagged, appealed) }
  scope :expired, -> { pending.where(created_at: ...Danbooru.config.moderation_period.ago) }

  scope :has_notes, -> { where.not(last_noted_at: nil) }
  scope :for_user, ->(user_id) { where(uploader_id: user_id) }

  if PostVersion.enabled?
    has_many :versions, -> { order(version: :asc, id: :asc) }, class_name: "PostVersion", dependent: :destroy
  end

  def self.new_from_upload(upload_media_asset, tag_string: nil, rating: nil, parent_id: nil, source: nil, artist_commentary: {}, is_pending: nil, add_artist_tag: false)
    upload = upload_media_asset.upload
    media_asset = upload_media_asset.media_asset

    # XXX depends on CurrentUser
    commentary = ArtistCommentary.new(**artist_commentary)

    if add_artist_tag
      tag_string = "#{tag_string} #{upload_media_asset.source_extractor&.artists.to_a.map { it.tag.name }.join(" ")}".strip
      tag_string += " " if tag_string.present?
    end

    pending = !upload.uploader.is_contributor? || is_pending.to_s.truthy?

    Post.new(
      uploader: upload.uploader,
      md5: media_asset&.md5,
      file_ext: media_asset&.file_ext,
      file_size: media_asset&.file_size,
      image_width: media_asset&.image_width,
      image_height: media_asset&.image_height,
      source: source.to_s,
      tag_string: tag_string,
      rating: rating,
      parent_id: parent_id,
      is_pending: pending,
      status: pending ? :pending : :active,
      artist_commentary: commentary,
    )
  end

  concerning :FileMethods do
    def seo_tags
      presenter.humanized_essential_tag_string.gsub(/[^a-z0-9]+/, "_").gsub(/(?:^_+)|(?:_+$)/, "").gsub(/_{2,}/, "_")
    end

    def file(type = :original)
      media_asset.variant(type).open_file!
    end

    def tagged_file_url(tagged_filenames: !CurrentUser.user.disable_tagged_filenames?)
      slug = seo_tags if tagged_filenames
      media_asset.variant(:original).file_url(slug)
    end

    def tagged_large_file_url(tagged_filenames: !CurrentUser.user.disable_tagged_filenames?)
      slug = seo_tags if tagged_filenames

      if media_asset.has_variant?(:sample)
        media_asset.variant(:sample).file_url(slug)
      else
        media_asset.variant(:original).file_url(slug)
      end
    end

    def file_url
      media_asset.variant(:original).file_url
    end

    def large_file_url
      if media_asset.has_variant?(:sample)
        media_asset.variant(:sample).file_url
      else
        media_asset.variant(:original).file_url
      end
    end

    def preview_file_url
      # XXX hack to return placeholder thumbnail for Flash files the /posts.json API.
      return Danbooru.config.storage_manager.file_url("/images/flash-preview.png") if media_asset.is_flash?
      media_asset.variant(:"180x180").file_url
    end

    def file_url_for(user)
      if user.default_image_size == "large" && image_width > Danbooru.config.large_image_width
        tagged_large_file_url(tagged_filenames: !user.disable_tagged_filenames?)
      else
        tagged_file_url(tagged_filenames: !user.disable_tagged_filenames?)
      end
    end

    def is_image?
      file_ext.in?(%w[jpg gif png webp avif])
    end

    def is_flash?
      file_ext =~ /swf/i
    end

    def is_video?
      file_ext.in?(%w[webm mp4])
    end

    def is_ugoira?
      file_ext =~ /zip/i
    end

    def has_preview?
      is_image? || is_video? || is_ugoira?
    end
  end

  concerning :ImageMethods do
    def has_large?
      return false if has_tag?("animated_gif") || has_tag?("animated_png") || has_tag?("animated_webp")
      return true if is_ugoira?
      is_image? && image_width.present? && image_width > Danbooru.config.large_image_width
    end

    alias_method :has_large, :has_large?

    def large_image_width
      if has_large?
        [Danbooru.config.large_image_width, image_width.to_i].min
      else
        image_width.to_i
      end
    end

    def large_image_height
      ratio = Danbooru.config.large_image_width.to_f / image_width.to_f
      if has_large? && ratio < 1
        (image_height * ratio).to_i.clamp(1..)
      else
        image_height
      end
    end

    def image_width_for(user)
      if user.default_image_size == "large"
        large_image_width
      else
        image_width
      end
    end

    def image_height_for(user)
      if user.default_image_size == "large"
        large_image_height
      else
        image_height
      end
    end

    def resize_percentage
      return 100 if image_width.to_i == 0
      100 * large_image_width.to_f / image_width.to_f
    end

    # XXX
    def current_image_size
      (has_large? && CurrentUser.default_image_size == "large") ? "large" : "original"
    end
  end

  concerning :ApprovalMethods do
    def in_modqueue?
      is_pending? || is_flagged? || is_appealed?
    end

    def is_active?
      !is_deleted? && !in_modqueue?
    end

    def is_appealed?
      is_deleted? && appeals.any?(&:pending?)
    end

    def is_appealable?
      is_deleted? && !is_appealed?
    end

    # True if the user has ever approved the post, even if it was flagged or deleted afterwards.
    def approved_by?(user) #: bool
      approver_id == user.id || approvals.any? { |approval| approval.user_id == user.id }
    end

    def autoban
      if has_tag?("paid_reward") || tags.any? { |tag| tag.artist? && tag.artist&.is_banned? }
        self.is_banned = true
      end
    end
  end

  concerning :PresenterMethods do
    def presenter
      @presenter ||= PostPresenter.new(self)
    end

    def status_flags
      flags = [] #: Array[String]
      flags << "pending" if is_pending?
      flags << "flagged" if is_flagged?
      flags << "deleted" if is_deleted?
      flags << "banned" if is_banned?
      flags.join(" ")
    end

    # g => 0, s => 1, q => 2, e => 3
    def rating_id
      RATINGS.keys.index(rating)
    end

    def pretty_rating
      RATINGS.fetch(rating)
    end

    def is_nsfw?
      rating.in?(%w[q e])
    end

    def parsed_source
      Source::URL.parse(source) if web_source?
    end

    def normalized_source
      parsed_source&.page_url || source
    end
  end

  concerning :TagMethods do
    def tag_array
      tag_string.split
    end

    def tag_array_was
      tag_string_was.split
    end

    def tags
      Tag.where(name: tag_array)
    end

    def tags_was
      Tag.where(name: tag_array_was)
    end

    def added_tags
      tags - tags_was
    end

    def removed_tags
      tags_was - tags
    end

    def update_tag_post_counts
      decrement_tags = tag_array_was - tag_array

      increment_tags = tag_array - tag_array_was
      if increment_tags.any?
        Tag.increment_post_counts(increment_tags)
      end
      if decrement_tags.any?
        Tag.decrement_post_counts(decrement_tags)
      end
    end

    # Update tag_count_general, tag_count_copyright, etc.
    def update_tag_category_counts
      counts = tags.map { |tag| tag.category_name.downcase }.tally

      TagCategory.categories.each do |category_name|
        send("tag_count_#{category_name}=", counts.fetch(category_name, 0))
      end

      self.tag_count = tag_array.size
    end

    def merge_old_changes
      # The edit form sends the parent ID the user saw ("" for none). If they didn't change it, keep the current parent.
      if !old_parent_id.nil? && old_parent_id.to_s.presence&.to_i == parent_id
        self.parent_id = parent_id_before_last_save || parent_id_was
      end

      if old_source == source.to_s
        self.source = source_before_last_save || source_was
      end

      if old_rating == rating
        self.rating = rating_before_last_save || rating_was
      end

      @post_edit = PostEdit.new(self, tag_string_was, old_tag_string || tag_string_was, tag_string)
    end

    # A `before_validation` hook because `normalize_tags` needs the media asset to add automatic tags.
    def validate_media_asset_is_active
      return if media_asset.present?

      errors.add(:base, "The file isn't available. It may have failed to upload or been deleted. Try uploading it again")
      throw :abort
    end

    # XXX should be a `validate` hook instead of `before_validation` hook
    def validate_new_tags
      return if CurrentUser.user.nil? || CurrentUser.user.is_builder?

      new_tags = post_edit.effective_added_tag_names.reject { |name| Tag.exists?(name: name) }

      if RateLimiter.limited?(action: "post:validate_new_tags", user: CurrentUser.user, cost: new_tags.size, rate: MAX_NEW_TAGS.to_f / MAX_NEW_TAGS_INTERVAL, burst: MAX_NEW_TAGS, minimum_points: -0.1)
        errors.add(:base, "You can't create more than #{MAX_NEW_TAGS.to_i} new tags per #{MAX_NEW_TAGS_INTERVAL.inspect}. Wait a while and try again")
        throw :abort # XXX This causes a transaction rollback which means the rate limit doesn't get properly updated.
      end
    end

    def normalize_tags
      self.tag_string = Tag.create_for_list(post_edit.tag_names).uniq.sort.join(" ")
    end

    def add_automatic_tags(tags)
      tags -= %w[incredibly_absurdres absurdres highres lowres flash video ugoira animated_gif animated_png animated_webp exif_rotation non-repeating_animation non-web_source wide_image tall_image]

      if tags.size >= 30
        tags -= ["tagme"]
      elsif tags.empty?
        tags << "tagme"
      end

      if image_width >= 10_000 || image_height >= 10_000
        tags << "incredibly_absurdres"
      end
      if image_width >= 3200 || image_height >= 2400
        tags << "absurdres"
      end
      if image_width >= 1600 || image_height >= 1200
        tags << "highres"
      end
      if image_width <= 500 && image_height <= 500
        tags << "lowres"
      end

      if image_width >= 1024 && image_width.to_f / image_height >= 4
        tags << "wide_image"
      elsif image_height >= 1024 && image_height.to_f / image_width >= 4
        tags << "tall_image"
      end

      if is_flash?
        tags << "flash"
      end

      if is_video?
        tags << "video"
      end

      if is_ugoira?
        tags << "ugoira"
      end

      if source.present? && !web_source?
        tags << "non-web_source"
      end

      # A bad_link is an image URL from a recognized site that can't be converted to a page URL.
      case parsed_source&.bad_link?
      when true
        tags << "bad_link"
      when false
        tags -= ["bad_link"]
      when nil
        # it's unknown whether it's a bad link or not; don't add or remove the tag
      end

      # A bad_source is a source from a recognized site that isn't an image url or a page url.
      case parsed_source&.bad_source?
      when true
        tags << "bad_source"
      when false
        tags -= ["bad_source"]
      when nil
        # it's unknown whether it's a bad source or not; don't add or remove the tag
      end

      # Allow only Flash files to be manually tagged as `animated`; GIFs, PNGs, WebPs, videos, and ugoiras are automatically tagged.
      tags -= ["animated"] unless is_flash?
      tags << "animated" if media_asset.is_animated?
      tags << "animated_gif" if media_asset.is_animated_gif?
      tags << "animated_png" if media_asset.is_animated_png?
      tags << "animated_webp" if media_asset.is_animated_webp?

      tags << "greyscale" if media_asset.is_greyscale?
      tags << "exif_rotation" if media_asset.is_rotated?
      tags << "non-repeating_animation" if media_asset.is_non_repeating_animation?
      tags << "ai-generated" if media_asset.is_ai_generated?

      # Allow Flash files to be manually tagged as `sound`; other files are automatically tagged.
      tags -= ["sound"] unless is_flash?
      tags << "sound" if media_asset.has_sound?

      tags
    end

    def apply_post_metatags
      added_favgroups = []

      post_edit.post_metatag_terms.each do |metatag|
        case [metatag.name, metatag.value]
        in "-pool", name
          pool = Pool.find_by_name(name)

          if pool.nil?
            warnings.add(:base, "Couldn't remove post from pool: Pool not found")
          else
            pool.remove!(self)
          end

        in "pool", "none"
          remove_from_all_pools

        in "pool", name
          pool = Pool.find_by_name(name)

          if pool.nil?
            warnings.add(:base, "Couldn't add post to pool: Pool not found")
          else
            pool.add!(self)
            warnings.add(:base, "Couldn't add post to pool ##{pool.id}: #{pool.errors.full_messages.join("; ")}") if pool.errors.any?
          end

        in "newpool", name
          pool = Pool.find_by_name(name)

          # XXX Race condition: two edits using the same new name at once can both try to create the pool.
          if pool.nil?
            pool = Pool.create(name: name, description: "This pool was automatically generated", post_ids: [id])
            warnings.add(:base, "Couldn't create pool: #{pool.errors.full_messages.join("; ")}") if pool.errors.any?
          else
            pool.add!(self)
            warnings.add(:base, "Couldn't add post to pool ##{pool.id}: #{pool.errors.full_messages.join("; ")}") if pool.errors.any?
          end

        in "newfavgroup", name
          favgroup = CurrentUser.user.favorite_groups.find_by_name_or_id(name, CurrentUser.user)

          # XXX Race condition: two edits using the same new name at once can both try to create the favgroup.
          if favgroup.nil?
            raise User::PrivilegeError unless Pundit.policy!(CurrentUser.user, FavoriteGroup).create?
            favgroup = FavoriteGroup.create(name: name, creator: CurrentUser.user, post_ids: [id])
            warnings.add(:base, "Couldn't create favgroup: #{favgroup.errors.full_messages.join("; ")}") if favgroup.errors.any?
          else
            favgroup.add(self)
            warnings.add(:base, "Couldn't add post to favgroup ##{favgroup.id}: #{favgroup.errors.full_messages.join("; ")}") if favgroup.errors.any? && added_favgroups.exclude?(favgroup)
          end

          added_favgroups << favgroup

        in "fav", name
          raise User::PrivilegeError unless Pundit.policy!(CurrentUser.user, Favorite.new(post: self)).create?
          Favorite.create(post: self, user: CurrentUser.user)

        in "-fav", name
          raise User::PrivilegeError unless Pundit.policy!(CurrentUser.user, Favorite.new(post: self)).create?
          Favorite.destroy_by(post: self, user: CurrentUser.user)

        in "upvote", name
          vote!(1, CurrentUser.user)

        in "downvote", name
          vote!(-1, CurrentUser.user)

        in "-upvote", name
          unvote!(1, CurrentUser.user)

        in "-downvote", name
          unvote!(-1, CurrentUser.user)

        in "status", "active"
          raise User::PrivilegeError unless CurrentUser.is_approver?
          approvals.create!(user: CurrentUser.user)

        in "status", "banned"
          raise User::PrivilegeError unless CurrentUser.is_approver?
          ban!(CurrentUser.user)

        in "-status", "banned"
          raise User::PrivilegeError unless CurrentUser.is_approver?
          unban!(CurrentUser.user)

        in "disapproved", reason
          raise User::PrivilegeError unless CurrentUser.is_approver?
          disapprovals.find_or_initialize_by(user: CurrentUser.user).update!(reason: reason.downcase)

        in "child", "none"
          children.select { |post| Pundit.policy!(CurrentUser.user, post).update? }.each do |post|
            post.update!(parent_id: nil)
          end

        in "-child", ids
          next if ids.blank?

          children.where_numeric_matches(:id, ids).select { |post| Pundit.policy!(CurrentUser.user, post).update? }.each do |post|
            post.update!(parent_id: nil)
          end

        # Only allow post IDs, like `1` or `1,2,3`, not `any`, `>1`, or `1..5`, which match arbitrary posts.
        in "child", ids
          next unless ids.match?(/\A\d+(,\d+)*\z/)

          Post.where_numeric_matches(:id, ids).where.not(id: [id, parent_id].compact).limit(10).select { |post| Pundit.policy!(CurrentUser.user, post).update? }.each do |post|
            post.update!(parent_id: id)
          end

        in "-favgroup", name
          favgroup = CurrentUser.user.favorite_groups.find_by_name_or_id(name, CurrentUser.user)

          if favgroup.nil?
            warnings.add(:base, "Couldn't remove post from favgroup: Favgroup not found")
          else
            favgroup.remove(self)
          end

        in "favgroup", name
          favgroup = CurrentUser.user.favorite_groups.find_by_name_or_id(name, CurrentUser.user)

          if favgroup.nil?
            warnings.add(:base, "Couldn't add post to favgroup: Favgroup not found")
          else
            favgroup.add(self)
            warnings.add(:base, "Couldn't add post to favgroup ##{favgroup.id}: #{favgroup.errors.full_messages.join("; ")}") if favgroup.errors.any? && added_favgroups.exclude?(favgroup)
            added_favgroups << favgroup
          end

        else
          # Ignore values that aren't handled here, like `status:pending`, which only applies to new posts.
          nil

        end
      rescue Searchable::SearchError
        # Skip invalid values, like `-child:foo`, but still apply the rest of the metatags.
        next
      rescue User::PrivilegeError
        warnings.add(:base, "Couldn't apply #{metatag.name}: metatag: You don't have permission")
      rescue ActiveRecord::RecordInvalid => e
        warnings.add(:base, "Couldn't apply #{metatag.name}: metatag: #{e.record.errors.full_messages.join("; ")}")
      end
    rescue StandardError
      # XXX Ignore errors, because failing here would leave a new post version for an edit that didn't go through.
      nil
    end

    def apply_pre_metatags
      post_edit.pre_metatag_terms.each do |metatag|
        case [metatag.name, metatag.value]
        in "parent", ("none" | "0")
          self.parent_id = nil

        in "-parent", /\A\d+\z/ => new_parent_id
          if parent_id == new_parent_id.to_i
            self.parent_id = nil
          end

        in "parent", /\A\d+\z/ => new_parent_id
          self.parent_id = new_parent_id

        in "rating", /\A([#{RATINGS.keys.join}])/o
          self.rating = $1

        in "source", "none"
          self.source = ""

        in "source", value
          self.source = value

        in "status", "pending"
          if new_record?
            self.is_pending = true
            self.status = :pending
          end

        in category, name if category.in?(PostEdit::CATEGORIZATION_METATAGS)
          Tag.find_or_create_by_name(name, category: category, current_user: CurrentUser.user)

        else
          nil

        end
      end
    end

    def web_source?
      source.match?(%r{\Ahttps?://}i)
    end

    def file_source?
      source.starts_with?("file://")
    end

    def has_tag?(tag)
      tag_array.include?(tag)
    end

    def add_tag(*tags)
      self.tag_string = [tag_string, *tags].join(" ").strip
    end

    def remove_tag(*tags)
      self.tag_string = (tag_array - tags).join(" ")
    end

    def tag_categories
      @tag_categories ||= Tag.categories_for(tag_array)
    end

    def typed_tags(name)
      @typed_tags ||= {} #: Hash[String, Array[String]]
      @typed_tags[name] ||= begin
        tag_array.select do |tag|
          tag_categories[tag] == TagCategory.mapping[name]
        end
      end
    end

    TagCategory.categories.each do |category|
      define_method("tag_string_#{category}") do
        typed_tags(category).join(" ")
      end
    end
  end

  concerning :FavoriteMethods do
    def favorited_by?(user)
      return false if user.is_anonymous?
      Favorite.exists?(post: self, user: user)
    end

    def favorite_groups
      FavoriteGroup.for_post(id)
    end

    def remove_from_fav_groups
      FavoriteGroup.for_post(id).find_each do |favgroup|
        favgroup.remove(self)
      end
    end
  end

  concerning :PoolMethods do
    def pools
      Pool.where_array_includes_all(:post_ids, [id])
    end

    def remove_from_all_pools
      pools.find_each do |pool|
        pool.remove!(self)
      end
    end
  end

  concerning :VoteMethods do
    def vote!(score, voter)
      # Ignore vote if user doesn't have permission to vote.
      return unless Pundit.policy!(voter, PostVote.new(post: self)).create?

      with_lock do
        votes.create!(user: voter, score: score) unless votes.active.exists?(user: voter, score: score)
        reload # PostVote.create modifies our score. Reload to get the new score.
      end
    end

    def unvote!(score, voter)
      # Ignore unvote if user doesn't have permission to vote.
      return unless Pundit.policy!(voter, PostVote.new(post: self)).create?

      with_lock do
        votes.active.find_by(user: voter, score: score)&.soft_delete!(updater: voter)
        reload # PostVote#soft_delete! modifies our score. Reload to get the new score.
      end
    end
  end

  concerning :ParentMethods do
    # @rbs skip
    def parent=(new_parent)
      self.parent_id = new_parent&.id
    end

    def parent_id=(new_parent_id)
      super

      # Allow reversing a parent-child relationship by making the child into the parent without creating a loop.
      if parent != self && parent&.parent == self
        parent.parent_id = nil
      end
    end

    # The list of this post's ancestors (its parent, grandparent, great-grandparent, etc). Stops after MAX_PARENT_DEPTH
    # posts, since longer chains aren't allowed. If the chain loops, the posts in the loop repeat until the limit, so
    # the chain counts as too deep.
    def ancestors #: Array[Post]
      ancestors = [] #: Array[Post]
      parent = self.parent

      while parent.present? && ancestors.size < MAX_PARENT_DEPTH
        ancestors << parent
        parent = parent.parent
      end

      ancestors
    end

    # @rbs return: Integer -- The total number of levels in the entire parent-child tree. A post with no parent or
    #   children has depth 1; a post with a parent but no children has depth 2; a post with a parent and one level of
    #   children has depth 3; etc.
    def parent_hierarchy_depth
      ancestors.size + child_height(ancestors) + 1
    end

    # @rbs return: Integer -- The number of levels of child posts this post has. A post with no children has height 0; a
    #   post with children but no grandchildren has height 1; a post with grandchildren but no great-grandchildren has
    #   height 2; etc. The given ancestors aren't counted as children, so a child that's becoming this post's parent
    #   isn't counted twice.
    def child_height(ancestors = [])
      ancestors += [self]
      (children - ancestors).map { |child| child.child_height(ancestors) + 1 }.max || 0
    end

    # Recompute the flags from the children in SQL, and only write them if they changed. Skips validations and
    # callbacks, so posts with old invalid data still get updated.
    def update_has_children_flag
      posts = Post.arel_table
      has_children = children.arel.exists
      has_active_children = children.undeleted.arel.exists

      Post.where(id: id)
          .where(posts[:has_children].is_distinct_from(has_children).or(posts[:has_active_children].is_distinct_from(has_active_children)))
          .update_all(has_children: has_children, has_active_children: has_active_children, updated_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations

      self.has_children, self.has_active_children = Post.where(id: id).pick(:has_children, :has_active_children)
      clear_attribute_changes(%i[has_children has_active_children])
    end

    def update_parent_on_destroy
      parent&.update_has_children_flag
    end

    def update_children_on_destroy
      # Skip validations if they fail, so children with old invalid data don't keep pointing at the deleted post.
      children.each { |child| child.update(parent: nil) || child.save!(validate: false) }
    end

    def update_parent_on_save
      return unless saved_change_to_parent_id? || saved_change_to_is_deleted?

      parent.update_has_children_flag if parent.present?
      Post.find(parent_id_before_last_save).update_has_children_flag if parent_id_before_last_save.present?
    rescue StandardError
      # XXX Ignore errors, because failing here would leave a new post version for an edit that didn't go through.
      nil
    end

    def give_favorites_to_parent(current_user = CurrentUser.user)
      return if parent.nil?

      transaction do
        favorites.each do |fav|
          fav.destroy!
          Favorite.create(post: parent, user: fav.user)
        end
      end

      ModAction.log("moved favorites from post ##{id} to post ##{parent.id}", :post_move_favorites, subject: self, user: current_user)
    end

    def has_visible_children?
      return true if has_active_children?
      return true if has_children? && CurrentUser.user.show_deleted_children?
      return true if has_children? && is_deleted?
      false
    end

    def has_visible_children
      has_visible_children?
    end
  end

  concerning :DeletionMethods do
    # Schedule the post to be expunged in the background. Expunging is very slow
    # due to file transfer latency and when it breaks it's hard to recover from.
    def expunge_later!(user = CurrentUser.user)
      ExpungePostJob.perform_later(post: self, user: user)
    end

    def expunge!(current_user = CurrentUser.user)
      # Lock the post so that two concurrent expunges can't both run. Raises RecordNotFound if the post is already gone.
      with_lock do
        Post.without_timeout do
          ModAction.log("permanently deleted post ##{id} (md5=#{md5})", :post_permanent_delete, subject: nil, user: current_user)

          # Move the files before updating tag counts so the tag rows aren't locked during slow file transfers.
          media_asset.trash!(current_user, log: false)
          update_children_on_destroy
          Tag.decrement_post_counts(tag_array)
          remove_from_all_pools
          remove_from_fav_groups
          destroy
          update_parent_on_destroy
        end
      end

      remove_iqdb # this is non-transactional
    end

    def ban!(current_user)
      with_lock do
        next if is_banned?
        update_column(:is_banned, true)
        update_media_asset_privacy
        ModAction.log("banned post ##{id}", :post_ban, subject: self, user: current_user)
      end
    end

    def unban!(current_user)
      with_lock do
        next unless is_banned?
        update_column(:is_banned, false)
        update_media_asset_privacy
        ModAction.log("unbanned post ##{id}", :post_unban, subject: self, user: current_user)
      end
    end

    # Update whether the post's current and old files are private, after the post is banned, unbanned, or replaced.
    def update_media_asset_privacy
      assets = MediaAsset.where(md5: md5).or(MediaAsset.where(id: replacements.pluck(:old_media_asset_id)))
      assets.includes(:post, :replaced_posts).order(:id).each(&:update_privacy!)
    end

    def delete!(reason, move_favorites: false, user: CurrentUser.user)
      with_lock do
        automated = (user == User.system)

        flags.pending.update!(status: :succeeded)
        appeals.pending.update!(status: :rejected)

        begin
          flags.create!(reason: reason, is_deletion: true, creator: user, status: :succeeded)
        rescue ActiveRecord::RecordInvalid => e
          errors.add(:base, e.record.errors.full_messages.join("; "))
          raise ActiveRecord::Rollback
        end

        was_pending = is_pending?
        update!(is_deleted: true, is_pending: false, is_flagged: false, status: :deleted)

        # XXX This must happen *after* the `is_deleted` flag is set to true (issue #3419).
        give_favorites_to_parent if move_favorites

        uploader.upload_limit.update_limit!(was_pending, false)

        unless automated
          ModAction.log("deleted post ##{id}, reason: #{reason}", :post_delete, subject: self, user: user)
        end
      end
    end
  end

  concerning :VersionMethods do
    # XXX `create_version` must be called before `apply_post_metatags` because
    # `apply_post_metatags` may update the post itself, which will clear all
    # changes to the post and make saved_change_to_*? return false.
    def create_version(force = false)
      if new_record? || saved_change_to_watched_attributes? || force
        create_new_version
      end
    end

    def saved_change_to_watched_attributes?
      saved_change_to_rating? || saved_change_to_source? || saved_change_to_parent_id? || saved_change_to_tag_string?
    end

    def merge_version?
      prev = versions.last
      prev && prev.updater_id == CurrentUser.user.id && prev.updated_at > 1.hour.ago
    end

    def create_new_version
      User.where(id: CurrentUser.id).update_all("post_update_count = post_update_count + 1")
      PostVersion.queue(self) if PostVersion.enabled?
    end

    # Revert to a previous version.
    #
    # @rbs version: PostVersion -- The version to revert to.
    # @rbs attributes: Array[Symbol] -- The attributes the user is allowed to change. The others are left as they are.
    # @rbs return: bool -- False if the old version is no longer valid.
    def revert_to(version, attributes:)
      update({
        tag_string: version.tags,
        rating: version.rating,
        source: version.source,
        parent_id: version.parent_id,
      }.slice(*attributes))
    end
  end

  concerning :NoteMethods do
    def can_have_notes?
      is_image?
    end

    def has_notes?
      last_noted_at.present?
    end

    def copy_notes_to(other_post, copy_tags: NOTE_COPY_TAGS)
      transaction do
        if id == other_post.id
          errors.add(:base, "Source and destination posts are the same")
          return false
        end
        unless has_notes?
          errors.add(:post, "has no notes")
          return false
        end

        notes.active.each do |note|
          note.copy_to(other_post)
        end

        dummy = Note.new
        if notes.active.length == 1
          dummy.body = "Copied 1 note from post ##{id}."
        else
          dummy.body = "Copied #{notes.active.length} notes from post ##{id}."
        end
        dummy.is_active = false
        dummy.post_id = other_post.id
        dummy.x = dummy.y = dummy.width = dummy.height = 0
        dummy.save

        copy_tags.each do |tag|
          other_post.remove_tag(tag)
          other_post.add_tag(tag) if has_tag?(tag)
        end

        other_post.has_embedded_notes = has_embedded_notes
        other_post.save
      end
    end
  end

  concerning :SearchMethods do
    class_methods do
      # Return a set of up to N random posts. May return less if it can't find enough posts.
      #
      # Works by generating N random MD5s and picking the closest post below each MD5 (or above it if there aren't any
      # posts below it). For small searches, this procedure is noticeably biased. It may return less than N posts and
      # some posts may be more likely to be returned than others. This is because MD5s aren't evenly distributed for
      # small searches.
      #
      #: (?Integer limit) -> Post::ActiveRecord_Relation
      def random(limit = 1)
        md5_below = reselect(:md5).where("posts.md5 < md5((n + r)::text)").reorder(md5: :desc).limit(1)
        md5_above = reselect(:md5).where("posts.md5 >= md5((n + r)::text)").reorder(md5: :asc).limit(1)

        random_md5s = Arel.sql(<<~SQL.squish, md5_below.arel.ast, md5_above.arel.ast, Integer(limit) + 1)
          WITH RECURSIVE random_md5s (n, r, md5) AS (
              SELECT 0, random(), NULL::text
            UNION ALL
              SELECT
                n+1,
                r+1,
                (((?) UNION ALL (?)) LIMIT 1)
              FROM random_md5s
              WHERE n+1 < ?
          )
          SELECT DISTINCT md5 FROM random_md5s
        SQL

        where(Arel.sql("posts.md5 IN (?)", random_md5s)).reorder("random()")
      end

      def sample(query, sample_size)
        user_tag_match(query, safe_mode: false).reorder(:md5).limit(sample_size)
      end

      # unflattens the tag_string into one tag per row.
      def with_unflattened_tags
        joins("CROSS JOIN unnest(string_to_array(tag_string, ' ')) AS tag")
      end

      def with_comment_stats
        relation = left_outer_joins(:comments).group(:id).select("posts.*")
        relation = relation.select("COUNT(comments.id) AS comment_count")
        relation = relation.select("COUNT(comments.id) FILTER (WHERE comments.is_deleted = TRUE)  AS deleted_comment_count")
        relation = relation.select("COUNT(comments.id) FILTER (WHERE comments.is_deleted = FALSE) AS active_comment_count")
        relation
      end

      def with_note_stats
        relation = left_outer_joins(:notes).group(:id).select("posts.*")
        relation = relation.select("COUNT(notes.id) AS note_count")
        relation = relation.select("COUNT(notes.id) FILTER (WHERE notes.is_active = TRUE)  AS active_note_count")
        relation = relation.select("COUNT(notes.id) FILTER (WHERE notes.is_active = FALSE) AS deleted_note_count")
        relation
      end

      def with_flag_stats
        relation = left_outer_joins(:flags).group(:id).select("posts.*")
        relation.select("COUNT(post_flags.id) AS flag_count")
      end

      def with_appeal_stats
        relation = left_outer_joins(:appeals).group(:id).select("posts.*")
        relation = relation.select("COUNT(post_appeals.id) AS appeal_count")
        relation
      end

      def with_approval_stats
        relation = left_outer_joins(:approvals).group(:id).select("posts.*")
        relation = relation.select("COUNT(post_approvals.id) AS approval_count")
        relation
      end

      def with_disapproval_stats
        relation = left_outer_joins(:disapprovals).group(:id).select("posts.*")
        relation = relation.select("COUNT(post_disapprovals.id) AS disapproval_count")
        relation
      end

      def with_replacement_stats
        relation = left_outer_joins(:replacements).group(:id).select("posts.*")
        relation = relation.select("COUNT(post_replacements.id) AS replacement_count")
        relation
      end

      def with_child_stats
        relation = left_outer_joins(:children).group(:id).select("posts.*")
        relation = relation.select("COUNT(children_posts.id) AS child_count")
        relation = relation.select("COUNT(children_posts.id) FILTER (WHERE children_posts.is_deleted = TRUE)  AS deleted_child_count")
        relation = relation.select("COUNT(children_posts.id) FILTER (WHERE children_posts.is_deleted = FALSE) AS active_child_count")
        relation
      end

      def with_pool_stats
        pool_posts = Pool.joins("CROSS JOIN unnest(post_ids) AS post_id").select(:id, :is_deleted, :category, "post_id").arel.as("pools")
        join = arel_table.join(pool_posts, Arel::Nodes::OuterJoin).on(pool_posts[:post_id].eq(arel_table[:id]))
        relation = joins(join.join_sources).group(:id).select("posts.*")

        relation = relation.select("COUNT(pools.id) AS pool_count")
        relation = relation.select("COUNT(pools.id) FILTER (WHERE pools.is_deleted = TRUE) AS deleted_pool_count")
        relation = relation.select("COUNT(pools.id) FILTER (WHERE pools.is_deleted = FALSE) AS active_pool_count")
        relation = relation.select("COUNT(pools.id) FILTER (WHERE pools.category = 'series') AS series_pool_count")
        relation = relation.select("COUNT(pools.id) FILTER (WHERE pools.category = 'collection') AS collection_pool_count")
        relation
      end

      def with_stats(tables)
        return all if tables.empty?

        relation = tables.reduce(all) do |rel, table|
          case table
          when "comment" then rel.with_comment_stats
          when "note" then rel.with_note_stats
          when "flag" then rel.with_flag_stats
          when "appeal" then rel.with_appeal_stats
          when "approval" then rel.with_approval_stats
          when "disapproval" then rel.with_disapproval_stats
          when "replacement" then rel.with_replacement_stats
          when "child" then rel.with_child_stats
          when "pool" then rel.with_pool_stats
          else raise ArgumentError, "unknown stats table: #{table.inspect}"
          end
        end

        from(relation.arel.as("posts"))
      end

      def available_for_moderation(user, type)
        disapproved = user.post_disapprovals.where("post_disapprovals.post_id = posts.id").arel.exists

        case type.to_s
        when "seen"
          in_modqueue.where(disapproved)
        when "unseen"
          in_modqueue.where.not(disapproved)
        else
          in_modqueue
        end
      end

      def metatag_matches(name, value, current_user = User.anonymous, quoted: false)
        case name
        when "id"
          attribute_matches(value, :id)
        when "md5"
          attribute_matches(value, :md5, :md5, exact: policy(current_user).search_modes[:md5] != :all)
        when "pixelhash"
          attribute_matches(value, MediaAsset.arel_table[:pixel_hash], :md5, exact: MediaAsset.policy(current_user).search_modes[:pixel_hash] != :all).joins(:media_asset)
        when "width"
          attribute_matches(value, MediaAsset.arel_table[:image_width]).joins(:media_asset)
        when "height"
          attribute_matches(value, MediaAsset.arel_table[:image_height]).joins(:media_asset)
        when "mpixels"
          attribute_matches(value, Arel.sql("(media_assets.image_width * media_assets.image_height) / 1000000.0"), :float).joins(:media_asset)
        when "ratio"
          attribute_matches(value, Arel.sql("ROUND(media_assets.image_width::numeric / NULLIF(media_assets.image_height, 0), 2)"), :ratio).joins(:media_asset)
        when "score"
          attribute_matches(value, :score)
        when "upvotes"
          attribute_matches(value, :up_score)
        when "downvotes"
          attribute_matches(value, Arel.sql("ABS(posts.down_score)"))
        when "favcount"
          attribute_matches(value, :fav_count)
        when "filesize"
          attribute_matches(value, MediaAsset.arel_table[:file_size], :filesize).joins(:media_asset)
        when "filetype"
          attribute_matches(value, MediaAsset.arel_table[:file_ext], :enum).joins(:media_asset)
        when "date"
          attribute_matches(value, :created_at, :date)
        when "age"
          attribute_matches(value, :created_at, :age)
        when "pixiv", "pixiv_id"
          attribute_matches(value, :pixiv_id)
        when "tagcount"
          attribute_matches(value, :tag_count)
        when "duration"
          attribute_matches(value, MediaAsset.arel_table[:duration], :duration).joins(:media_asset)
        when "is"
          is_matches(value, current_user)
        when "has"
          has_matches(value)
        when "status"
          status_matches(value, current_user)
        when "parent"
          parent_matches(value)
        when "child"
          child_matches(value)
        when "rating"
          rating_matches(value)
        when "embedded"
          embedded_matches(value)
        when "source"
          source_matches(value, quoted)
        when "disapproved"
          disapproved_matches(value, current_user)
        when "commentary"
          commentary_matches(value, quoted)
        when "note"
          note_matches(value)
        when "comment"
          comment_matches(value, current_user)
        when "search"
          saved_search_matches(value, current_user)
        when "pool"
          pool_matches(value)
        when "ordpool"
          ordpool_matches(value)
        when "favgroup"
          favgroup_matches(value, current_user)
        when "ordfavgroup"
          ordfavgroup_matches(value, current_user)
        when "fav"
          favorites_include(value, current_user)
        when "ordfav"
          ordfav_matches(value, current_user)
        when "ordvote"
          ordvote_matches(value, current_user)
        when "reacted"
          reacted_by(value)
        when "unaliased"
          tags_include(value)
        when "exif"
          exif_matches(value)
        when "ai"
          ai_tags_include(value)
        when "user"
          uploader_matches(value)
        when "approver"
          approver_matches(value)
        when "flagger"
          user_subquery_matches(PostFlag.unscoped.category_matches("normal"), value, current_user)
        when "appealer"
          user_subquery_matches(PostAppeal.unscoped, value, current_user)
        when "commenter", "comm"
          user_subquery_matches(Comment.unscoped, value, current_user)
        when "commentaryupdater", "artcomm"
          user_subquery_matches(ArtistCommentaryVersion.unscoped, value, current_user, field: :updater)
        when "noter"
          user_subquery_matches(NoteVersion.unscoped.where(version: 1), value, current_user, field: :updater)
        when "noteupdater"
          user_subquery_matches(NoteVersion.unscoped, value, current_user, field: :updater)
        when "upvoter", "upvote"
          user_subquery_matches(PostVote.active.positive.visible(current_user), value, current_user, field: :user)
        when "downvoter", "downvote"
          user_subquery_matches(PostVote.active.negative.visible(current_user), value, current_user, field: :user)
        when *PostQueryBuilder::CATEGORY_COUNT_METATAGS
          short_category = name.delete_suffix("tags")
          category = TagCategory.short_name_mapping[short_category]
          attribute_matches(value, :"tag_count_#{category}")
        when *PostQueryBuilder::COUNT_METATAGS
          attribute_matches(value, arel_table[name])
        when "random"
          all # handled elsewhere
        when "limit"
          all
        when "order"
          all
        else
          raise NotImplementedError, "metatag not implemented"
        end
      end

      def is_matches(value, current_user = User.anonymous)
        case value.downcase
        when "parent"
          where(has_children: true)
        when "child"
          where.not(parent: nil)
        when "wiki_image"
          where(id: DtextLink.wiki_page.embedded_post.select("link_target::integer"))
        when *AutocompleteService::POST_STATUSES
          status_matches(value, current_user)
        when *MediaAsset::FILE_TYPES
          attribute_matches(value, MediaAsset.arel_table[:file_ext], :enum).joins(:media_asset)
        when *Post::RATINGS.values.map(&:downcase)
          rating_matches(value)
        when *Post::RATING_ALIASES.keys
          where(rating: Post::RATING_ALIASES.fetch(value.downcase))
        else
          none
        end
      end

      def has_matches(value)
        case value.downcase
        when "parent"
          where.not(parent: nil)
        when "child", "children"
          where(has_children: true)
        when "source"
          where.not(source: "")
        when "appeals"
          where(PostAppeal.where("post_appeals.post_id = posts.id").arel.exists)
        when "flags"
          where(PostFlag.by_users.where("post_flags.post_id = posts.id").arel.exists)
        when "replacements"
          where(PostReplacement.where("post_replacements.post_id = posts.id").arel.exists)
        when "comments"
          where(Comment.undeleted.where("comments.post_id = posts.id").arel.exists)
        when "commentary"
          where(ArtistCommentary.undeleted.where("artist_commentaries.post_id = posts.id").arel.exists)
        when "notes"
          where(Note.active.where("notes.post_id = posts.id").arel.exists)
        when "pools"
          where(id: Pool.undeleted.select("unnest(post_ids)"))
        else
          none
        end
      end

      def status_matches(status, current_user = User.anonymous)
        case status.downcase
        when "pending"
          pending
        when "flagged"
          flagged
        when "appealed"
          appealed
        when "modqueue"
          in_modqueue
        when "deleted"
          deleted
        when "banned"
          banned
        when "active"
          active
        when "unmoderated"
          available_for_moderation(current_user, :unseen)
        when "all", "any"
          where("TRUE")
        else
          none
        end
      end

      def parent_matches(parent)
        case parent.downcase
        when "none"
          where(parent: nil)
        when "any"
          where.not(parent: nil)
        when "pending", "flagged", "appealed", "modqueue", "deleted", "banned", "active", "unmoderated"
          where.not(parent: nil).where(parent: status_matches(parent))
        when /\A\d+\z/
          # XXX must use `attribute_matches(parent, :parent_id)` instead of `where(parent_id: parent)` so that `-parent:1` works
          where(id: parent).or(attribute_matches(parent, :parent_id))
        else
          none
        end
      end

      def child_matches(child)
        case child.downcase
        when "none"
          where(has_children: false)
        when "any"
          where(has_children: true)
        when "pending", "flagged", "appealed", "modqueue", "deleted", "banned", "active", "unmoderated"
          where(has_children: true).where(children: status_matches(child))
        else
          none
        end
      end

      def rating_matches(rating)
        where(rating: rating.downcase.split(",").map(&:first))
      end

      def source_matches(source, quoted = false)
        if source.empty?
          where(source: "")
        elsif source.downcase == "none" && !quoted
          where(source: "")
        else
          where_ilike(:source, source + "*")
        end
      end

      def embedded_matches(embedded)
        if embedded.truthy?
          bit_flags_match(:has_embedded_notes, true)
        elsif embedded.falsy?
          bit_flags_match(:has_embedded_notes, false)
        else
          none
        end
      end

      def commentary_matches(query, quoted = false)
        case query.downcase
        in "none" | "false" unless quoted
          where(ArtistCommentary.undeleted.where("artist_commentaries.post_id = posts.id").arel.exists.not)
        in "any" | "true" unless quoted
          where(artist_commentary: ArtistCommentary.undeleted)
        in "translated" unless quoted
          where(artist_commentary: ArtistCommentary.translated)
        in "untranslated" unless quoted
          where(artist_commentary: ArtistCommentary.untranslated)
        else
          where(artist_commentary: ArtistCommentary.text_matches(query))
        end
      end

      def disapproved_matches(query, current_user = User.anonymous)
        if query.downcase.in?(PostDisapproval::REASONS)
          where(disapprovals: PostDisapproval.where(reason: query.downcase))
        else
          user = User.find_by_name(query)
          where(disapprovals: PostDisapproval.visible_for_search(:user, current_user).where(user: user))
        end
      end

      def note_matches(query)
        where(notes: Note.where_text_matches(:body, query))
      end

      def comment_matches(query, current_user)
        where(comments: Comment.visible_for_search(:body, current_user).where_text_matches(:body, query))
      end

      def saved_search_matches(label, current_user = User.anonymous)
        case label.downcase
        when "all"
          where(id: SavedSearch.post_ids_for(current_user.id))
        else
          where(id: SavedSearch.post_ids_for(current_user.id, label: label))
        end
      end

      def pool_matches(pool_name)
        case pool_name.downcase
        when "none"
          where.not(id: Pool.select("unnest(post_ids)"))
        when "any"
          where(id: Pool.select("unnest(post_ids)"))
        when "series"
          where(id: Pool.series.select("unnest(post_ids)"))
        when "collection"
          where(id: Pool.collection.select("unnest(post_ids)"))
        when /\*/
          where(id: Pool.name_contains(pool_name).select("unnest(post_ids)"))
        else
          where(id: Pool.named(pool_name).select("unnest(post_ids)"))
        end
      end

      def ordpool_matches(pool_name)
        # XXX unify with Pool#posts
        pool_posts = Pool.named(pool_name).joins("CROSS JOIN unnest(pools.post_ids) WITH ORDINALITY AS row(post_id, pool_index)").select(:post_id, :pool_index).arel.as("pool_posts")
        joins(arel_table.join(pool_posts).on(pool_posts[:post_id].eq(arel_table[:id])).join_sources).order("pool_posts.pool_index ASC")
      end

      def favgroup_matches(query, current_user)
        case query.downcase
        when "none"
          favgroups = FavoriteGroup.where(creator: current_user)
          where.not(id: favgroups.select("unnest(post_ids)"))
        when "any"
          favgroups = FavoriteGroup.where(creator: current_user)
          where(id: favgroups.select("unnest(post_ids)"))
        else
          favgroup = FavoriteGroup.visible(current_user).name_or_id_matches(query, current_user)
          where(id: favgroup.select("unnest(post_ids)"))
        end
      end

      def ordfavgroup_matches(query, current_user)
        # XXX unify with FavoriteGroup#posts
        favgroup = FavoriteGroup.visible(current_user).name_or_id_matches(query, current_user)
        favgroup_posts = favgroup.joins("CROSS JOIN unnest(favorite_groups.post_ids) WITH ORDINALITY AS row(post_id, favgroup_index)").select(:post_id, :favgroup_index).arel.as("favgroup_posts")
        joins(arel_table.join(favgroup_posts).on(favgroup_posts[:post_id].eq(arel_table[:id])).join_sources).order("favgroup_posts.favgroup_index ASC")
      end

      def favorites_include(username, current_user = User.anonymous)
        favuser = User.find_by_name(username)

        if favuser.present? && Pundit.policy!(current_user, favuser).can_see_favorites?
          where(id: favuser.favorites.select(:post_id))
        else
          none
        end
      end

      def ordfav_matches(username, current_user = User.anonymous)
        user = User.find_by_name(username)

        if user.present? && Pundit.policy!(current_user, user).can_see_favorites?
          joins(:favorites).merge(Favorite.where(user: user)).order("favorites.id DESC")
        else
          none
        end
      end

      def ordvote_matches(username, current_user = User.anonymous)
        user = User.find_by_name(username)

        if user.present?
          joins(:votes).merge(PostVote.active.visible(current_user).where(user: user)).order("post_votes.id DESC")
        else
          none
        end
      end

      def reacted_by(username)
        reactor = User.find_by_name(username)

        if reactor.present?
          where(id: reactor.post_reactions.select(:model_id))
        else
          none
        end
      end

      def exif_matches(string)
        joins(:media_asset).merge(MediaAsset.exif_matches(string))
      end

      def ai_tags_include(value, default_confidence: ">=50")
        name, confidence = value.split(",")
        confidence = (confidence || default_confidence).to_s.delete("%")

        tag = Tag.find_by_name_or_alias(name)
        return none if tag.nil?

        if confidence == "0"
          ai_tags = AITag.joins(:media_asset).where(tag: tag)
          where.not(ai_tags.where("media_assets.md5 = posts.md5").arel.exists)
        else
          ai_tags = AITag.joins(:media_asset).where(tag: tag).where_numeric_matches(:score, confidence)
          where(ai_tags.where("media_assets.md5 = posts.md5").arel.exists)
        end
      end

      def uploader_matches(username)
        case username.downcase
        when "any"
          where.not(uploader: nil)
        when "none"
          where(uploader: nil)
        else
          user = User.find_by_name(username)
          return none if user.nil?
          where(uploader: user)
        end
      end

      def approver_matches(username)
        case username.downcase
        when "any"
          where.not(approver: nil)
        when "none"
          where(approver: nil)
        else
          user = User.find_by_name(username)
          return none if user.nil?

          # XXX must use `attribute_matches(user.id, :approver_id)` instead of `where(approver: user)` so that `-approver:evazion` works
          attribute_matches(user.id, :approver_id)
        end
      end

      def user_subquery_matches(subquery, username, current_user, field: :creator)
        subquery = subquery.where("post_id = posts.id").select(1)

        if username.downcase == "any"
          where(subquery.arel.exists)
        elsif username.downcase == "none"
          where.not(subquery.arel.exists)
        else
          user = User.find_by_name(username)
          return none if user.nil?
          subquery = subquery.visible_for_search(field, current_user).where(field => user)
          where(subquery.arel.exists)
        end
      end

      def order_matches(order)
        case order.to_s.downcase
        when "id", "id_asc"
          reorder("posts.id ASC")

        when "id_desc"
          reorder("posts.id DESC")

        when "md5", "md5_desc"
          reorder("posts.md5 DESC")

        when "md5_asc"
          reorder("posts.md5 ASC")

        when "score", "score_desc"
          reorder("posts.score DESC, posts.id DESC")

        when "score_asc"
          reorder("posts.score ASC, posts.id ASC")

        when "upvotes", "upvotes_desc"
          reorder("posts.up_score DESC, posts.id DESC")

        when "upvotes_asc"
          reorder("posts.up_score ASC, posts.id ASC")

        # XXX down_score is negative so order:downvotes sorts lowest-to-highest so that most downvoted is first.
        when "downvotes", "downvotes_desc"
          reorder("posts.down_score ASC, posts.id ASC")

        when "downvotes_asc"
          reorder("posts.down_score DESC, posts.id DESC")

        when "favcount"
          reorder("posts.fav_count DESC, posts.id DESC")

        when "favcount_asc"
          reorder("posts.fav_count ASC, posts.id ASC")

        when "created_at", "created_at_desc"
          reorder("posts.created_at DESC")

        when "created_at_asc"
          reorder("posts.created_at ASC")

        when "change", "change_desc"
          reorder("posts.updated_at DESC, posts.id DESC")

        when "change_asc"
          reorder("posts.updated_at ASC, posts.id ASC")

        when "comment", "comm"
          reorder("posts.last_commented_at DESC NULLS LAST, posts.id DESC")

        when "comment_asc", "comm_asc"
          reorder("posts.last_commented_at ASC NULLS LAST, posts.id ASC")

        when "comment_bumped"
          reorder("posts.last_comment_bumped_at DESC NULLS LAST")

        when "comment_bumped_asc"
          reorder("posts.last_comment_bumped_at ASC NULLS FIRST")

        when "note"
          reorder("posts.last_noted_at DESC NULLS LAST")

        when "note_asc"
          reorder("posts.last_noted_at ASC NULLS FIRST")

        when "artcomm"
          joins(:artist_commentary).reorder("artist_commentaries.updated_at DESC")

        when "artcomm_asc"
          joins(:artist_commentary).reorder("artist_commentaries.updated_at ASC")

        when "mpixels", "mpixels_desc"
          # Use "w*h/1000000", even though "w*h" would give the same result, so this can use the posts_mpixels index.
          joins(:media_asset).reorder(Arel.sql("media_assets.image_width * media_assets.image_height / 1000000.0 DESC"))

        when "mpixels_asc"
          joins(:media_asset).reorder(Arel.sql("media_assets.image_width * media_assets.image_height / 1000000.0 ASC"))

        when "portrait"
          joins(:media_asset).reorder(Arel.sql("media_assets.image_width::numeric / media_assets.image_height::numeric ASC"))

        when "landscape"
          joins(:media_asset).reorder(Arel.sql("media_assets.image_width::numeric / media_assets.image_height::numeric DESC"))

        when "filesize", "filesize_desc"
          joins(:media_asset).reorder("media_assets.file_size DESC")

        when "filesize_asc"
          joins(:media_asset).reorder("media_assets.file_size ASC")

        when /\A(?<column>#{PostQueryBuilder::COUNT_METATAGS.join("|")})(_(?<direction>asc|desc))?\z/o
          column = $~[:column]
          direction = $~[:direction] || "desc"
          reorder("posts.#{column}" => direction, "posts.id" => direction)

        when "tagcount", "tagcount_desc"
          reorder("posts.tag_count DESC")

        when "tagcount_asc"
          reorder("posts.tag_count ASC")

        when "duration", "duration_desc"
          joins(:media_asset).reorder("media_assets.duration DESC NULLS LAST, posts.id DESC")

        when "duration_asc"
          joins(:media_asset).reorder("media_assets.duration ASC NULLS LAST, posts.id ASC")

        # arttags_desc, copytags_desc, chartags_desc, gentags_desc, metatags_desc
        when /\A(#{TagCategory.short_name_list.join("|")})tags(_desc)?\z/o
          reorder("posts.tag_count_#{TagCategory.short_name_mapping[$1]} DESC")

        # arttags_asc, copytags_asc, chartags_asc, gentags_asc, metatags_asc
        when /\A(#{TagCategory.short_name_list.join("|")})tags_asc\z/o
          reorder("posts.tag_count_#{TagCategory.short_name_mapping[$1]} ASC")

        when "random"
          reorder("random()")

        when "rank"
          where("posts.score > 0 and posts.created_at >= ?", 2.days.ago).reorder(Arel.sql("log(3, posts.score) + (extract(epoch from posts.created_at) - extract(epoch from timestamp '2005-05-24')) / 35000 DESC"))

        when "modqueue", "modqueue_desc"
          reorder(queued_at_sql.desc, arel_table[:id].desc)

        when "modqueue_asc"
          reorder(queued_at_sql.asc, arel_table[:id].asc)

        when "disapproved", "disapproved_desc"
          reorder(disapproved_at_sql.desc, arel_table[:id].desc)

        when "disapproved_asc"
          reorder(disapproved_at_sql.asc, arel_table[:id].asc)

        when "none"
          reorder(nil)

        else
          reorder("posts.id DESC")
        end
      end

      # Sort by subqueries instead of joins, because a GROUP BY or extra SELECT columns would break counting the posts or
      # using the search as a subquery. Joining pre-aggregated tables is slow for small searches, like the modqueue.
      def queued_at_sql
        flagged_at = PostFlag.where("post_flags.post_id = posts.id").select("MAX(post_flags.created_at)").arel
        appealed_at = PostAppeal.where("post_appeals.post_id = posts.id").select("MAX(post_appeals.created_at)").arel

        sql_function(:greatest, arel_table[:created_at], flagged_at, appealed_at)
      end

      def disapproved_at_sql
        disapproved_at = PostDisapproval.where("post_disapprovals.post_id = posts.id").select("MAX(post_disapprovals.created_at)")
        Arel::Nodes::Grouping.new(disapproved_at.arel)
      end

      def tags_include(*tags)
        where_array_includes_all(Arel.sql("string_to_array(posts.tag_string, ' ')"), tags)
      end

      def raw_tag_match(tag)
        Post.where_array_includes_all(Arel.sql("string_to_array(posts.tag_string, ' ')"), [tag])
      end

      # Perform a tag search as an anonymous user. No tag limit is enforced.
      def anon_tag_match(query)
        user_tag_match(query, User.anonymous, tag_limit: nil, safe_mode: false)
      end

      # Perform a tag search as the system user, DanbooruBot. The search will
      # have moderator-level permissions. No tag limit is enforced.
      def system_tag_match(query)
        user_tag_match(query, User.system, tag_limit: nil, safe_mode: false)
      end

      # Perform a tag search as the current user, or as another user.
      #
      # @rbs query: String -- the tag search to perform
      # @rbs user: User -- the user to perform the search as
      # @rbs tag_limit: Integer -- the maximum number of tags allowed per search.
      #   An exception will be raised if the search has too many tags.
      # @rbs safe_mode: bool -- if true, automatically add rating:s to the search
      # @rbs return: Post::ActiveRecord_Relation -- the set of resulting posts
      def user_tag_match(query, user = CurrentUser.user, tag_limit: user.tag_query_limit, safe_mode: CurrentUser.safe_mode?)
        post_query = PostQuery.normalize(query, current_user: user, tag_limit: tag_limit, safe_mode: safe_mode)
        post_query.validate_tag_limit!
        posts = post_query.with_implicit_metatags.posts
        and_relation(posts)
      end

      def search(params, current_user)
        q = search_attributes(params, current_user: current_user)

        if params[:tags].present?
          q = q.where(id: user_tag_match(params[:tags], current_user).select(:id))
        end

        if params[:order].present?
          q = q.order_matches(params[:order])
        else
          q = q.apply_default_order(params)
        end

        q
      end
    end
  end

  concerning :PixivMethods do
    def parse_pixiv_id
      self.pixiv_id = nil
      self.pixiv_id = parsed_source.work_id if parsed_source.is_a?(Source::URL::Pixiv)
    end
  end

  concerning :RegenerationMethods do
    def regenerate_later!(category, user)
      RegeneratePostJob.perform_later(post: self, category: category, user: user)
    end

    def regenerate!(category, user)
      if category == "iqdb"
        update_iqdb

        ModAction.log("regenerated IQDB for post ##{id}", :post_regenerate_iqdb, subject: self, user: user)
      else
        media_asset.regenerate!

        ModAction.log("regenerated image samples for post ##{id}", :post_regenerate, subject: self, user: user)
      end
    end
  end

  concerning :IqdbMethods do
    def update_iqdb
      # performs IqdbClient.new.add_post(post)
      IqdbAddPostJob.perform_later(self) if IqdbClient.new.enabled?
    end

    def remove_iqdb
      # performs IqdbClient.new.remove(id)
      IqdbRemovePostJob.perform_later(id) if IqdbClient.new.enabled?
    end
  end

  concerning :ValidationMethods do
    def validate_parent_metatags
      post_edit.invalid_parent_metatags.each do |metatag|
        errors.add(:base, "Could not update parent (#{metatag} is not a valid post ID)")
      end
    end

    def validate_parent_id
      return unless parent_id_changed?

      if !parent_id_before_type_cast.to_s.strip.match?(/\A\d*\z/)
        errors.add(:parent_id, "is not a valid post ID")
      end
    end

    # Setting a child post as the parent swaps them, which also changes the child, so the user must be able to edit it.
    def validate_parent_swap_permission
      return unless parent&.parent_id_changed? && CurrentUser.user.present?
      return if Pundit.policy!(CurrentUser.user, parent).update?

      errors.add(:base, "Could not set post ##{parent.id} as parent (you don't have permission to edit post ##{parent.id})")
    end

    def validate_no_parent_cycles
      return unless parent_id_changed?

      if in?(ancestors)
        errors.add(:base, "Post cannot have itself as a parent")
        throw :abort # Abort to avoid additional error about parent-child chain being more than 4 levels deep
      end
    end

    def validate_parent_depth
      return unless parent_id_changed?

      if parent_hierarchy_depth > MAX_PARENT_DEPTH
        errors.add(:base, "Post cannot have a parent-child chain more than #{MAX_PARENT_DEPTH} levels deep")
      end
    end

    def validate_child_count
      return unless parent_id_changed? && parent.present?

      if parent.children.count >= MAX_CHILD_POSTS
        errors.add(:base, "post ##{parent_id} cannot have more than #{MAX_CHILD_POSTS} child posts")
      end
    end

    def uploader_is_not_limited
      if uploader.upload_limit.limited?
        errors.add(:uploader, "have reached your upload limit. Please wait for your pending uploads to be approved before uploading more")
        throw :abort # Don't bother returning other validation errors if we're upload-limited.
      end
    end

    def post_is_not_allowed
      return if uploader.posts.active.exists?

      blocked_tags = Danbooru.config.new_uploader_blocked_ai_tags
      if blocked_tags.present? && ai_tags_match?(blocked_tags)
        errors.add(:base, "Post failed, try again later")
        throw :abort # Don't bother returning other validation errors
      end
    end

    def validate_changed_tags
      return if CurrentUser.user.nil? || uploader == CurrentUser.user || CurrentUser.user.is_builder?

      changed_tags = added_tags + removed_tags

      if RateLimiter.limited?(action: "post:validate_changed_tags", user: CurrentUser.user, cost: changed_tags.size, rate: MAX_CHANGED_TAGS.to_f / MAX_CHANGED_TAGS_INTERVAL, burst: MAX_CHANGED_TAGS, minimum_points: -0.1)
        errors.add(:base, "You can't add or remove more than #{MAX_CHANGED_TAGS.to_i} tags per #{MAX_CHANGED_TAGS_INTERVAL.inspect}. Wait a while and try again")
        throw :abort
      end
    end

    def validate_tag_count
      return if CurrentUser.user == User.system

      if tag_array.size > MAX_TAG_COUNT
        errors.add(:base, "Post cannot have more than #{MAX_TAG_COUNT} tags")
      end
    end

    def validate_metatag_count
      if post_edit.post_metatag_terms.size > MAX_METATAGS
        errors.add(:base, "You can't use more than #{MAX_METATAGS} metatags like pool: or favgroup: in one edit")
      end
    end

    def added_tags_are_valid
      new_tags = added_tags.select(&:empty?)
      new_artist_tags, new_general_tags = new_tags.partition(&:artist?)

      if new_general_tags.present?
        n = new_general_tags.size
        tag_wiki_links = new_general_tags.map { |tag| "[[#{tag.name}]]" }
        warnings.add(:base, "Created #{n} new #{(n == 1) ? "tag" : "tags"}: #{tag_wiki_links.join(", ")}")
      end

      new_artist_tags.each do |tag|
        if tag.artist.blank?
          new_artist_path = Routes.new_artist_path(artist: { name: tag.name })
          warnings.add(:base, "Artist [[#{tag.name}]] requires an artist entry. \"Create new artist entry\":[#{new_artist_path}]")
        end
      end

      post_edit.invalid_added_tags.each do |tag|
        tag.errors.messages.each_value do |messages|
          warnings.add(:base, "Couldn't add tag: #{messages.join(";")}")
        end
      end

      deprecated_tags = post_edit.deprecated_added_tag_names
      if deprecated_tags.present?
        tag_list = deprecated_tags.map { |tag| "[[#{tag}]]" }.to_sentence
        warnings.add(:base, "The following tags are deprecated and could not be added: #{tag_list}")
      end
    end

    def removed_tags_are_valid
      attempted_removed_tags = post_edit.user_removed_tag_names
      unremoved_tags = tag_array & attempted_removed_tags

      if unremoved_tags.present?
        unremoved_tags_list = unremoved_tags.map { |t| "[[#{t}]]" }.to_sentence
        warnings.add(:base, "#{unremoved_tags_list} could not be removed. Check for implications and try again")
      end
    end

    def has_artist_tag
      return if !new_record?
      return if !web_source?
      return if has_tag?("artist_request") || has_tag?("official_art")
      return if tags.any?(&:artist?)
      return if Source::Extractor.find(source).is_a?(Source::Extractor::Null)

      warnings.add(:base, "Artist tag is required. Edit the post to add one. Ask on the forum if you need naming help")
    end

    def has_copyright_tag
      return if !new_record?
      return if has_tag?("copyright_request") || tags.any?(&:copyright?)

      warnings.add(:base, "Copyright tag is required. Consider adding [[copyright request]] or [[original]]")
    end

    def has_enough_tags
      return if !new_record?

      if tags.count(&:general?) < 10
        warnings.add(:base, "Uploads must have at least 10 general tags. Read [[howto:tag]] for guidelines on tagging your uploads")
      end
    end
  end

  concerning :ArtistCommentaryMethods do
    def remove_blank_artist_commentary
      self.artist_commentary = nil if !artist_commentary&.any_field_present?
    end
  end

  # @rbs tags: String
  def ai_tags_match?(tags)
    media_asset.ai_tags_match?(tags)
  end

  def safeblocked?
    CurrentUser.safe_mode? && (rating != "g" || Danbooru.config.safe_mode_restricted_tags.any? { |tag| tag.in?(tag_array) })
  end

  def levelblocked?(user = CurrentUser.user)
    # !user.is_gold? && RESTRICTED_TAGS.any? { |tag| has_tag?(tag) }
    user.id != uploader_id && !user.is_gold? && tag_string.match?(RESTRICTED_TAGS_REGEX)
  end

  def banblocked?(user = CurrentUser.user)
    is_banned? && !user.is_approver?
  end

  def visible?(user = CurrentUser.user)
    !safeblocked? && !levelblocked?(user) && !banblocked?(user)
  end

  def reload(options = nil)
    super
    @pools = nil
    @tag_categories = nil
    @typed_tags = nil
    self
  end

  def self.normalize_source(source)
    if source&.match?(%r{\Ahttps?://}i)
      source.to_s
    else
      source.to_s.strip.unicode_normalize(:nfc)
    end
  end

  def mark_as_translated(params)
    add_tag("check_translation") if params["check_translation"].to_s.truthy?
    remove_tag("check_translation") if params["check_translation"].to_s.falsy?

    add_tag("partially_translated") if params["partially_translated"].to_s.truthy?
    remove_tag("partially_translated") if params["partially_translated"].to_s.falsy?

    if has_tag?("check_translation") || has_tag?("partially_translated")
      add_tag("translation_request")
      remove_tag("translated")
    else
      add_tag("translated")
      remove_tag("translation_request")
    end

    save
  end

  def self.model_restriction
    where(is_pending: false, is_flagged: false, is_deleted: false)
  end

  def self.available_includes
    # attributes accessible through the ?only= parameter
    %i[
      uploader approver flags appeals events parent children notes
      comments approvals disapprovals replacements
      artist_commentary media_asset media_metadata ai_tags dtext_links
      embedding_wiki_pages
    ]
  end
end
