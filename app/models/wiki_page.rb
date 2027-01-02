# frozen_string_literal: true

class WikiPage < ApplicationRecord
  META_WIKIS = ["list_of_", "tag_group:", "pool_group:", "howto:", "about:", "help:", "template:", "api:"]
  MAX_WIKI_LENGTH = 80_000

  # Max wiki, external, forum, and embed links in a single wiki page. A few list wikis have over 1,500.
  MAX_LINKS = 2_500

  attribute :id, :id

  before_save :add_rename_warnings
  after_save :create_version

  normalizes :title, with: ->(title) { WikiPage.normalize_title(title) }

  normalizes :other_names, with: ->(other_names) { WikiPage.normalize_other_names(other_names) }

  array_attribute :other_names # XXX must come after `normalizes :other_names`
  dtext_attribute :body, media_embeds: true # defines :dtext_body

  validates :title, tag_name: true, presence: true, uniqueness: true, if: -> { new_record? || title_changed? }
  validates :body, visible_string: true, unless: -> { is_deleted? || other_names.present? }
  validates :body, length: { maximum: MAX_WIKI_LENGTH }, if: :body_changed?
  validates :other_names, length: { maximum: 80, too_long: "can't have more than 80 names" }, array: { length: { maximum: 100, too_long: "can't have names more than 100 characters long" }}, if: :other_names_changed?
  validates :is_deleted, :is_locked, boolean: true
  validate :validate_other_names, if: :other_names_changed?

  has_one :tag, foreign_key: "name", primary_key: "title"
  has_one :artist, -> { active }, foreign_key: "name", primary_key: "title"
  has_many :versions, -> { order("wiki_page_versions.id ASC") }, class_name: "WikiPageVersion", dependent: :destroy

  deletable
  has_dtext_links :body, validate: { max_links: MAX_LINKS, except_on: :revert }

  # XXX doesn't work; need to cast link_target from string to integer
  # has_many :embedded_posts, through: :dtext_links, source: :embedded_post

  scope :has_embedded_media, -> { where(id: DtextLink.wiki_page.embedded_media.select(:model_id)) }
  scope :no_embedded_media,  -> { where.not(id: DtextLink.wiki_page.embedded_media.select(:model_id)) }

  module SearchMethods
    def find_by_id_or_title(id)
      if id =~ /\A\d+\z/
        [find_by_id(id), :id]
      else
        [find_by_title(normalize_title(id)), :title]
      end
    end

    def titled(title)
      where(title: normalize_title(title))
    end

    def title_matches(title)
      where_like(:title, normalize_title(title))
    end

    def embedded_post_id_matches(post_id)
      where(id: DtextLink.wiki_page.embedded_post.where(link_target: post_id).select(:model_id))
    end

    def embedded_media_asset_id_matches(media_asset_id)
      where(id: DtextLink.wiki_page.embedded_media_asset.where(link_target: media_asset_id).select(:model_id))
    end

    def other_names_include(names)
      where_any_in_array_iequals("other_names", names.map { normalize_other_name(it) })
    end

    def other_names_match(names)
      wildcards, names = names.partition { it.include?("*") }
      return other_names_include(names) if wildcards.empty?

      other_names = WikiPage.from("unnest(other_names) AS other_name")
      matches = wildcards.map { other_names.where_ilike(Arel.sql("other_name"), normalize_other_name(it)) }.reduce(:or)

      # Find the exact names in a subquery, because Postgres can't use the index for them directly inside the OR.
      where(id: matches).or(where(id: other_names_include(names)))
    end

    def default_order
      order(updated_at: :desc)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)
      parsed = parse_search_params!(params, title_or_body_matches: :string, title_normalize: :string, other_names_match: [:string, { split: false }], linked_to: :string, not_linked_to: :string, embedded_post_id: :integer, embedded_media_asset_id: :integer, hide_deleted: :boolean, other_names_present: :boolean, has_embedded_media: :boolean)
      q = q.where_text_matches([:title, :body], parsed[:title_or_body_matches])

      if parsed[:title_normalize]
        q = q.where_like(:title, normalize_title(parsed[:title_normalize]))
      end

      if parsed[:other_names_match]
        q = q.other_names_match(parsed[:other_names_match])
      end

      if parsed[:linked_to]
        q = q.linked_to(parsed[:linked_to])
      end

      if parsed[:not_linked_to]
        q = q.not_linked_to(parsed[:not_linked_to])
      end

      if parsed[:embedded_post_id]
        q = q.embedded_post_id_matches(parsed[:embedded_post_id])
      end

      if parsed[:embedded_media_asset_id]
        q = q.embedded_media_asset_id_matches(parsed[:embedded_media_asset_id])
      end

      if parsed[:hide_deleted] == true
        q = q.where("is_deleted = false")
      end

      if parsed[:other_names_present] == true
        q = q.where("other_names is not null and other_names != '{}'")
      elsif parsed[:other_names_present] == false
        q = q.where("other_names is null or other_names = '{}'")
      end

      if parsed[:has_embedded_media] == true
        q = q.has_embedded_media
      elsif parsed[:has_embedded_media] == false
        q = q.no_embedded_media
      end

      case params[:order]
      when "title"
        q = q.order(title: :asc)
      when "post_count"
        q = q.includes(:tag).order("tags.post_count desc nulls last").order(title: :asc).references(:tags)
      else
        q = q.apply_default_order(params)
      end

      q
    end
  end

  extend SearchMethods

  def add_rename_warnings
    return unless title_changed?

    tag_was = Tag.find_by_name(Tag.normalize_name(title_was))
    if tag_was.present? && !tag_was.empty?
      warnings.add(:base, %{Warning: {{#{title_was}}} still has #{tag_was.post_count} #{"post".pluralize(tag_was.post_count)}. Be sure to move the posts})
    end

    broken_wikis = WikiPage.linked_to(title_was)
    if broken_wikis.count > 0
      broken_wiki_search = Routes.wiki_pages_path(search: { linked_to: title_was })
      warnings.add(:base, %{Warning: [[#{title_was}]] is still linked from "#{broken_wikis.count} #{"other wiki page".pluralize(broken_wikis.count)}":[#{broken_wiki_search}]. Update #{(broken_wikis.count > 1) ? "these wikis" : "this wiki"} to link to [[#{title}]] instead})
    end
  end

  def validate_other_names
    if other_names.present? && tag&.artist?
      errors.add(:base, "An artist wiki can't have other names")
    end
  end

  # Revert to a previous version.
  #
  # @rbs version: WikiPageVersion -- The version to revert to.
  # @rbs attributes: Array[Symbol] -- The attributes the user is allowed to change. The others are left as they are.
  # @rbs return: bool -- False if the old version is no longer valid.
  def revert_to(version, attributes:)
    assign_attributes({
      title: version.title,
      body: version.body,
      other_names: version.other_names,
      is_locked: version.is_locked,
    }.slice(*attributes))

    # Old versions can be over the link limits, so they can still be restored after the links are removed.
    save(context: :revert)
  end

  def self.normalize_title(title)
    title.to_s.downcase.gsub(/[[:space:]]+/, "_").squeeze("_").gsub(/\A[~_]+|_\z/, "")
  end

  def self.normalize_other_names(other_names)
    other_names.map { |name| normalize_other_name(name) }.uniq.compact_blank
  end

  def self.normalize_other_name(name)
    name.to_s.unicode_normalize(:nfkc).normalize_whitespace.gsub(/[[:space:]]+/, "_").squeeze("_").gsub(/\A_|_\z/, "")
  end

  # @rbs names: Array[String] -- A list of other names.
  # @rbs return: Hash[String, Array[String]] -- A hash mapping each name to the titles of the active wikis with that
  #   other name, ignoring case.
  def self.titles_for_other_names(names)
    other_names = names.index_with { normalize_other_name(it).downcase }

    # Return only the matching other names, compared by Postgres, so we don't load every other name of every matching
    # wiki. The tsquery condition lets this use an index.
    wikis = active.other_names_include(names).joins("CROSS JOIN LATERAL unnest(wiki_pages.other_names) AS other_name")
    matches = wikis.where("lower(other_name) IN (?)", other_names.values).distinct.pluck(:title, Arel.sql("lower(other_name)"))
    titles = matches.group_by(&:second).transform_values { it.map(&:first) }

    other_names.transform_values { titles.fetch(it, []) }
  end

  def pretty_title
    title.tr("_", " ")
  end

  def self.is_meta_wiki?(title)
    title.present? && title.starts_with?(*META_WIKIS)
  end

  def is_meta_wiki?
    WikiPage.is_meta_wiki?(title)
  end

  def wiki_page_changed?
    saved_change_to_title? || saved_change_to_body? || saved_change_to_is_locked? || saved_change_to_is_deleted? || saved_change_to_other_names?
  end

  def merge_version
    prev = versions.last
    prev.update(title: title, body: body, is_locked: is_locked, is_deleted: is_deleted, other_names: other_names)
  end

  def merge_version?
    prev = versions.last
    prev && prev.updater_id == CurrentUser.id && prev.updated_at > 1.hour.ago
  end

  def create_new_version
    versions.create(
      updater_id: CurrentUser.id,
      title: title,
      body: body,
      is_locked: is_locked,
      is_deleted: is_deleted,
      other_names: other_names,
    )
  end

  def create_version
    if wiki_page_changed?
      if merge_version?
        merge_version
      else
        create_new_version
      end
    end
  end

  def tags
    titles = DText.new(body).wiki_titles
    Tag.nonempty.undeprecated.named_or_aliased_in_order(titles)
  end

  def self.rewrite_wiki_links!(old_name, new_name)
    WikiPage.linked_to(old_name).each do |wiki|
      wiki.with_lock do
        wiki.body = DText.new(wiki.body).rewrite_wiki_links(old_name, new_name).to_s
        wiki.save!(validate: false)
      end
    end
  end

  def to_param
    if title =~ /\A\d+\z/
      "~#{title}"
    else
      title
    end
  end

  def self.model_restriction
    undeleted
  end

  def self.available_includes
    [:tag, :artist, :dtext_links]
  end
end
