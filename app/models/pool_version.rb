# frozen_string_literal: true

class PoolVersion < ApplicationRecord
  dtext_attribute :description # defines :dtext_description

  belongs_to :updater, class_name: "User", optional: true
  belongs_to :pool

  def self.enabled?
    true
  end

  module SearchMethods
    def default_order
      order(updated_at: :desc, id: :desc)
    end

    def for_user(user_id)
      where(updater_id: user_id)
    end

    def for_post_id(post_id)
      # The post ID columns are integer arrays, so IDs that don't fit in an integer can't match anything.
      return none unless post_id.between?(-(2**31), (2**31) - 1)

      where_array_includes_any(:added_post_ids, [post_id]).or(where_array_includes_any(:removed_post_ids, [post_id]))
    end

    def name_contains(name)
      name = normalize_name_for_search(name)
      name = "*#{name.escape_wildcards}*" unless name.include?("*")
      where_ilike(:name, name)
    end

    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      parsed = parse_search_params!(params, post_id: :integer, name_contains: :string, updater_name: :string)

      if parsed[:post_id]
        q = q.for_post_id(parsed[:post_id])
      end

      if parsed[:name_contains]
        q = q.name_contains(parsed[:name_contains])
      end

      if parsed[:updater_name]
        q = q.where(updater_id: User.name_to_id(parsed[:updater_name]))
      end

      if params[:is_new].to_s.truthy?
        q = q.where(version: 1)
      elsif params[:is_new].to_s.falsy?
        q = q.where("version != 1")
      end

      q.apply_default_order(params)
    end
  end

  extend SearchMethods

  def self.create_from_pool!(pool, updater)
    latest = PoolVersion.where(pool_id: pool.id).order(version: :desc, id: :desc).first

    if latest&.updated_at && latest.updater_id == updater&.id && pool.updated_at - latest.updated_at < 1.hour
      version = latest
      previous = PoolVersion.where(pool_id: pool.id, version: ...latest.version).order(version: :desc, id: :desc).first
    else
      version = PoolVersion.new(pool: pool, version: (latest&.version || 0) + 1)
      previous = latest
    end

    previous_post_ids = previous&.post_ids || []
    version.update!(
      post_ids: pool.post_ids,
      added_post_ids: pool.post_ids - previous_post_ids,
      removed_post_ids: previous_post_ids - pool.post_ids,
      updater: updater,
      description: pool.description,
      description_changed: previous.nil? || pool.description != previous.description,
      name: pool.name,
      name_changed: previous.nil? || pool.name != previous.name,
      created_at: pool.created_at,
      updated_at: pool.updated_at,
      is_active: pool.is_active?,
      is_deleted: pool.is_deleted?,
      category: pool.category,
    )
  end

  def self.normalize_name(name)
    name.gsub(/[_[:space:]]+/, "_").gsub(/\A_|_\z/, "")
  end

  def self.normalize_name_for_search(name)
    normalize_name(name).downcase
  end

  def previous
    @previous ||= PoolVersion.where("pool_id = ? and version < ?", pool_id, version).order(version: :desc).limit(1).to_a
    @previous.first
  end

  def self.status_fields
    {
      posts_changed?: "Posts",
      name: "Renamed",
      description: "Description",
      category: "Category",
      was_deleted?: "Deleted",
      was_undeleted?: "Undeleted",
      was_activated?: "Activated",
      was_deactivated?: "Deactivated",
    }
  end

  def posts_changed?
    previous.present? && post_ids != previous.post_ids
  end

  def was_deleted?
    previous.present? && is_deleted && !previous.is_deleted
  end

  def was_undeleted?
    previous.present? && !is_deleted && previous.is_deleted
  end

  def was_activated?
    previous.present? && is_active && !previous.is_active
  end

  def was_deactivated?
    previous.present? && !is_active && previous.is_active
  end

  def pretty_name
    name.tr("_", " ")
  end

  def self.available_includes
    [:updater, :pool]
  end
end
