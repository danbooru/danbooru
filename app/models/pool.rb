# frozen_string_literal: true

class Pool < ApplicationRecord
  RESERVED_NAMES = %w[none any series collection]
  POOL_ORDER_LIMIT = 1000
  MAX_DESCRIPTION_LENGTH = 20_000
  MAX_POST_COUNT = 25_000

  # Max wiki, external, forum, and embed links in a single pool description.
  MAX_LINKS = 1_000

  attribute :category, default: "series"
  array_attribute :post_ids, parse: /\d+/, cast: :to_i
  dtext_attribute :description # defines :dtext_description

  normalizes :name, with: ->(name) { name.unicode_normalize(:nfc).normalize_whitespace.gsub(/[[:space:]]+/, "_").squeeze("_").gsub(/\A_|_\z/, "") }
  normalizes :post_ids, with: ->(post_ids) { post_ids.uniq }

  validates :name, visible_string: true, uniqueness: { case_sensitive: false }, length: { minimum: 3, maximum: 170 }, if: -> { new_record? || name_changed? }
  validate :validate_name, if: -> { name.present? && name_changed? }
  validates :description, length: { maximum: MAX_DESCRIPTION_LENGTH }, if: :description_changed?
  validates :post_ids, length: { maximum: MAX_POST_COUNT, too_long: "can't have more than #{MAX_POST_COUNT} posts" }, if: :post_ids_changed?
  validates :category, inclusion: { in: %w[series collection] }
  validate :validate_post_ids_are_integers, if: :post_ids_changed?
  # Not `on: :update`, because that would skip it in `save(context: :revert)`.
  validate :validate_no_posts_added_to_deleted_pool, if: -> { persisted? && post_ids_changed? }
  after_save :create_version, if: :saved_changes?

  has_many :mod_actions, as: :subject, dependent: :destroy
  has_many :reactions, as: :model, dependent: :destroy

  deletable
  has_dtext_links :description, validate: { max_links: MAX_LINKS, except_on: :revert }

  scope :series, -> { where(category: "series") }
  scope :collection, -> { where(category: "collection") }

  module SearchMethods
    def name_contains(name)
      name = normalize_name_for_search(name)
      name = "*#{name.escape_wildcards}*" unless name.include?("*")
      where_ilike(:name, name)
    end

    def post_tags_match(query)
      posts = Post.user_tag_match(query).select(:id).reorder(nil)
      pools = Pool.joins("CROSS JOIN unnest(post_ids) AS post_id").group(:id).where("post_id IN (?)", posts)
      where(id: pools)
    end

    def default_order
      order(updated_at: :desc, id: :desc)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      if params[:post_tags_match]
        q = q.post_tags_match(params[:post_tags_match])
      end

      if params[:name_contains].present?
        q = q.name_contains(params[:name_contains])
      end

      if params[:linked_to].present?
        q = q.linked_to(params[:linked_to])
      end

      if params[:not_linked_to].present?
        q = q.not_linked_to(params[:not_linked_to])
      end

      case params[:category]
      when "series"
        q = q.series
      when "collection"
        q = q.collection
      end

      case params[:order]
      when "name"
        q = q.order("pools.name")
      when "created_at"
        q = q.order("pools.created_at desc")
      when "post_count"
        q = q.order(Arel.sql("cardinality(post_ids) desc")).default_order
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  extend SearchMethods

  def self.normalize_name_for_search(name)
    normalize_value_for(:name, name).downcase
  end

  def self.named(name)
    if name.to_s.match?(/\A\d+\z/)
      where(id: name.to_i)
    elsif name
      where_ilike(:name, normalize_name_for_search(name))
    else
      nil
    end
  end

  # Find a pool by ID or by exact name, ignoring case. Unlike `named`, `*` isn't treated as a wildcard.
  def self.find_by_name(name)
    if name.to_s.match?(/\A\d+\z/)
      find_by(id: name.to_i)
    elsif name
      where_iequals(:name, normalize_name_for_search(name)).first
    end
  end

  def versions
    raise NotImplementedError, "Archive service not configured" unless PoolVersion.enabled?
    PoolVersion.where(pool_id: id).order(:id)
  end

  def is_series?
    category == "series"
  end

  def pretty_name
    name.tr("_", " ")
  end

  def pretty_category
    category.titleize
  end

  # Revert to a previous version.
  #
  # @rbs version: PoolVersion -- The version to revert to.
  # @rbs attributes: Array[Symbol] -- The attributes the user is allowed to change. The others are left as they are.
  # @rbs return: bool -- False if the old version is no longer valid.
  def revert_to(version, attributes:)
    assign_attributes({
      post_ids: version.post_ids,
      name: version.name,
      description: version.description,
    }.slice(*attributes))

    # Old versions can be over the link limits, so they can still be restored after the links are removed.
    save(context: :revert)
  end

  def contains?(post_id)
    post_ids.include?(post_id)
  end

  def page_number(post_id)
    post_ids.find_index(post_id).to_i + 1
  end

  def validate_post_ids_are_integers
    if !post_ids_before_type_cast.compact_blank.all? { |id| id.to_s.match?(/\A-?[0-9]+\z/) }
      errors.add(:post_ids, "must be whole numbers")
    end
  end

  def validate_no_posts_added_to_deleted_pool
    if is_deleted? && (post_ids - post_ids_was).present?
      errors.add(:base, "You can't add posts to a deleted pool")
    end
  end

  def create_mod_action_for_delete
    ModAction.log("deleted pool ##{id} (name: #{name})", :pool_delete, subject: self, user: CurrentUser.user)
  end

  def create_mod_action_for_undelete
    ModAction.log("undeleted pool ##{id} (name: #{name})", :pool_undelete, subject: self, user: CurrentUser.user)
  end

  def add!(post)
    return if contains?(post.id)

    with_lock do
      update(post_ids: post_ids + [post.id])
    end
  end

  def remove!(post)
    return unless contains?(post.id)

    with_lock do
      reload
      update(post_ids: post_ids - [post.id])
    end
  end

  # XXX unify with PostQueryBuilder ordpool search
  def posts
    pool_posts = Pool.where(id: id).joins("CROSS JOIN unnest(pools.post_ids) WITH ORDINALITY AS row(post_id, pool_index)").select(:post_id, :pool_index).arel.as("pool_posts")
    Post.joins(Post.arel_table.join(pool_posts).on(pool_posts[:post_id].eq(Post.arel_table[:id])).join_sources).order("pool_posts.pool_index ASC")
  end

  def post_count
    post_ids.size
  end

  def first_post?(post_id)
    post_id == post_ids.first
  end

  def last_post?(post_id)
    post_id == post_ids.last
  end

  # XXX finds wrong post when the pool contains multiple copies of the same post (#2042).
  def previous_post_id(post_id)
    return nil if first_post?(post_id) || !contains?(post_id)

    n = post_ids.index(post_id) - 1
    post_ids[n]
  end

  def next_post_id(post_id)
    return nil if last_post?(post_id) || !contains?(post_id)

    n = post_ids.index(post_id) + 1
    post_ids[n]
  end

  # Get the cover post for each pool. The cover post is the first visible post in the pool
  # that the user can see.
  #
  # @rbs pools: Array[Pool] -- The pools to get the cover posts for.
  # @rbs user: User -- The user viewing the pools.
  # @rbs return: Hash[Pool, Post?] -- A hash of pools to their cover posts, or nil for pools where the user can't see
  #   any posts.
  def self.cover_posts(pools, user)
    first_posts = Post.includes(:media_asset).where(id: pools.filter_map { |pool| pool.post_ids.first }).index_by(&:id)

    # After we fetched all the first posts, we make sure they're all visible to the current user.
    # If not, we fetch in batches until we find the first visible post.
    pools.index_with do |pool|
      first_post = first_posts[pool.post_ids.first]
      next first_post if first_post&.visible?(user)

      pool.post_ids.first(100).drop(1).each_slice(20).lazy.flat_map { |ids| Post.includes(:media_asset).where(id: ids).in_order_of(:id, ids).to_a }.find { |post| post.visible?(user) }
    end
  end

  def create_version(updater: CurrentUser.user)
    if PoolVersion.enabled?
      PoolVersion.queue(self, updater)
    else
      Rails.logger.warn("Archive service is not configured. Pool versions will not be saved.")
    end
  end

  def last_page
    (post_count / CurrentUser.user.per_page.to_f).ceil
  end

  def validate_name
    case name.downcase
    when *RESERVED_NAMES
      errors.add(:name, "cannot be any of the following names: #{RESERVED_NAMES.to_sentence(last_word_connector: ", or ")}")
    when /,/
      errors.add(:name, "cannot contain commas")
    when /\*/
      errors.add(:name, "cannot contain asterisks")
    when /\A_/
      errors.add(:name, "cannot begin with an underscore")
    when /_\z/
      errors.add(:name, "cannot end with an underscore")
    when /__/
      errors.add(:name, "cannot contain consecutive underscores")
    when /[^[:graph:]]/
      errors.add(:name, "cannot contain non-printable characters")
    when /\A[0-9]+\z/
      errors.add(:name, "cannot contain only digits")
    end
  end

  def self.rewrite_wiki_links!(old_name, new_name)
    Pool.linked_to(old_name).each do |pool|
      pool.with_lock do
        pool.description = DText.new(pool.description).rewrite_wiki_links(old_name, new_name).to_s
        pool.save!(validate: false)
      end
    end
  end
end
