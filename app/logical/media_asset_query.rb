# frozen_string_literal: true

# A MediaAssetQuery is a tag search performed on media assets (or upload media assets) using AI tags.
class MediaAssetQuery
  extend Memoist

  METATAGS = %w[id md5 pixelhash width height duration mpixels ratio filesize filetype date age status is exif]
  MAX_TERMS = 10 # limit to prevent DoS with huge searches

  attr_reader :search_string, :max_terms

  delegate :to_infix, :to_pretty_string, to: :ast
  alias_method :to_s, :to_infix

  #: (String? search_string, ?max_terms: Integer) -> void
  def initialize(search_string, max_terms: MAX_TERMS)
    @search_string = search_string.to_s.strip
    @max_terms = max_terms
  end

  def self.search(search_string, max_terms: MAX_TERMS, **options)
    new(search_string, max_terms:).search(**options)
  end

  def ast
    @ast ||= PostQuery::Parser.parse(search_string, metatags: METATAGS, max_terms: max_terms)
  end

  def normalized_ast
    @normalized_ast ||= ast.to_nnf.rewrite_opts.trim
  end

  def search(current_user:, relation: MediaAsset.all, foreign_key: :id, score_range: (50..))
    filtered = relation.all
    unfiltered = filtered.unscoped.joins(filtered.joins_values)

    matches = normalized_ast.visit do |node, *children|
      case node.type
      in :all
        unfiltered.all
      in :none
        unfiltered.none
      in :tag
        tag_name, score = node.name.split(",")
        tag_score_range = score&.delete("%").presence || score_range

        ai_tag = AITag.named(tag_name).where_numeric_matches(:score, tag_score_range.to_s)
        unfiltered.where(ai_tag.where(AITag.arel_table[:media_asset_id].eq(unfiltered.arel_table[foreign_key])).arel.exists)
      in :metatag
        metatag_matches(node.name, node.value, unfiltered, current_user)
      in :wildcard
        unfiltered.none
      in :not
        children.first.negate_relation
      in :and
        joins = children.flat_map(&:joins_values)
        orders = children.flat_map(&:order_values)
        nodes = children.map { |child| child.joins(joins).order(orders) }
        nodes.reduce(&:and)
      in :or
        joins = children.flat_map(&:joins_values)
        orders = children.flat_map(&:order_values)
        nodes = children.map { |child| child.joins(joins).order(orders) }
        nodes.reduce(&:or)
      end
    end

    filtered.and_relation(matches)
  end

  def metatag_matches(name, value, relation, current_user)
    case name
    when "id"
      relation.attribute_matches(value, :id)
    when "md5"
      relation.attribute_matches(value, MediaAsset.arel_table[:md5], :md5, exact: MediaAsset.policy(current_user).search_modes[:md5] != :all)
    when "pixelhash"
      relation.attribute_matches(value, MediaAsset.arel_table[:pixel_hash], :md5, exact: MediaAsset.policy(current_user).search_modes[:pixel_hash] != :all)
    when "width"
      relation.attribute_matches(value, MediaAsset.arel_table[:image_width])
    when "height"
      relation.attribute_matches(value, MediaAsset.arel_table[:image_height])
    when "duration"
      relation.attribute_matches(value, MediaAsset.arel_table[:duration], :float)
    when "mpixels"
      relation.attribute_matches(value, Arel.sql("(media_assets.image_width * media_assets.image_height) / 1000000.0"), :float)
    when "ratio"
      relation.attribute_matches(value, Arel.sql("ROUND(media_assets.image_width::numeric / NULLIF(media_assets.image_height, 0), 2)"), :ratio)
    when "filesize"
      relation.attribute_matches(value, MediaAsset.arel_table[:file_size], :filesize)
    when "filetype"
      relation.attribute_matches(value, MediaAsset.arel_table[:file_ext], :enum)
    when "date"
      relation.attribute_matches(value, :created_at, :date)
    when "age"
      relation.attribute_matches(value, :created_at, :age)
    when "status"
      relation.attribute_matches(value, :status, :enum)
    when "is"
      relation.is_matches(value)
    when "exif"
      relation.exif_matches(value)
    end
  end
end
