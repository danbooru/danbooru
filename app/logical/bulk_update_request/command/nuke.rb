# frozen_string_literal: true

# Removes a tag or pool from all posts.
class BulkUpdateRequest::Command::Nuke < BulkUpdateRequest::Command
  def self.regex
    /\Anuke (?<tag_or_pool>[^[:space:]]+)\z/i
  end

  def initialize(params)
    @tag_or_pool = params[:tag_or_pool]
  end

  # The name of the tag to nuke, with aliases applied, or nil if the request isn't a plain tag (e.g. `~foo` or `(foo)`).
  def tag_name #: String?
    query = PostQuery.normalize(@tag_or_pool, apply_aliases: false)
    query.replace_aliases.tag_name if query.is_simple_tag? && query.tag_name == Tag.normalize_name(@tag_or_pool)
  end

  # The name or ID of the pool to nuke, or nil if the request isn't a plain pool (e.g. `~pool:foo` or `(pool:foo)`).
  def pool_name #: String?
    query = PostQuery.normalize(@tag_or_pool)
    query.find_metatag(:pool) if query.is_metatag?(:pool) && @tag_or_pool.downcase.start_with?("pool:")
  end

  def affected_pool
    Pool.find_by_name(pool_name)
  end

  def affected_tags
    [tag_name].compact
  end

  def edited_pools
    [affected_pool].compact
  end

  def process!(approved_at:, **)
    if pool_name.present?
      pool = affected_pool
      raise BulkUpdateRequest::Processor::Error, "Can't nuke {{#{@tag_or_pool}}} (pool doesn't exist)" if pool.nil?

      pool.with_lock do
        # Interrupted requests are rerun from the start, so the pool may have already been nuked by this request.
        next if pool.is_deleted? && pool.post_ids.empty?
        raise BulkUpdateRequest::Processor::Error, "{{#{@tag_or_pool}}} was modified after approval" if pool.updated_at > approved_at

        pool.update(is_deleted: true, post_ids: [])
      end
    elsif tag_name.present?
      TagImplication.active.where(consequent_name: tag_name).find_each(&:reject!)
      TagImplication.active.where(antecedent_name: tag_name).find_each(&:reject!)
      BulkUpdateRequest::Command::MassUpdate.mass_update(tag_name, "-#{tag_name}")
    end
  end

  def to_dtext
    if tag_name.present?
      "nuke [[#{@tag_or_pool}]]"
    else
      "nuke {{#{@tag_or_pool}}}"
    end
  end

  def validate(errors:, **)
    if tag_name.nil? && pool_name.nil?
      errors.add(:base, "Can't nuke {{#{@tag_or_pool}}} (must be a tag or a pool)")
    elsif pool_name && affected_pool.nil?
      errors.add(:base, "Can't nuke {{#{@tag_or_pool}}} (pool doesn't exist)")
    elsif @tag_or_pool.starts_with?("/")
      errors.add(:base, "Can't nuke {{#{@tag_or_pool}}} (use the full tag name instead of an abbreviation)")
    end
  end
end
