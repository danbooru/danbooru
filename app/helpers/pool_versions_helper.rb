# frozen_string_literal: true

module PoolVersionsHelper
  def pool_version_show_diff?(pool_version)
    return false if pool_version.previous.nil?

    pool_version.description != pool_version.previous.description
  end

  def pool_version_name_diff(pool_version)
    return "" if pool_version.previous.nil? || pool_version.name == pool_version.previous.name

    name_diff = diff_name_html(pool_version.name, pool_version.previous.name)
    %{<br><br><b>Rename:</b><br>&ensp;#{name_diff}</p>}.html_safe
  end

  def pool_version_post_diff(pool_version)
    diff = {} #: Hash[Symbol, Array[Integer]]

    if pool_version.previous.present?
      diff[:added_post_ids] = pool_version.post_ids - pool_version.previous.post_ids
      diff[:removed_post_ids] = pool_version.previous.post_ids - pool_version.post_ids
    else
      diff[:added_post_ids] = pool_version.added_post_ids
      diff[:removed_post_ids] = pool_version.removed_post_ids
    end

    render "pool_versions/diff", diff: diff
  end
end
