# frozen_string_literal: true

class MediaAssetPolicy < ApplicationPolicy
  def index?
    true
  end

  def destroy?
    user.is_admin?
  end

  def image?
    can_see_image?
  end

  # An asset without a post may be the old file of a replaced post, so it's hidden if the replaced post is hidden.
  def can_see_image?
    return false if record.removed?
    return false if !record.is_public? && !user.is_approver?

    if record.post.present?
      record.post.visible?(user)
    else
      record.replaced_posts.all? { |post| post.visible?(user) }
    end
  end

  def rate_limit_for_destroy(**_options)
    { rate: 20.0 / 1.minute, burst: 10 }
  end

  def rate_limit_for_image(**_options)
    { rate: 5.0 / 1.second, burst: 50 }
  end

  # Only allow exact matches on file hashes for non-moderators, so partial searches can't be used to find the md5s of
  # images the user can't see.
  def searchable_attributes
    hashes = %i[md5 pixel_hash file_key]
    hashes = [hashes.index_with(:exact)] unless user.is_moderator?

    %i[id created_at updated_at status file_ext file_size image_width image_height duration is_public] + hashes
  end

  def api_attributes
    attributes = super + [:variants]
    attributes -= [:md5, :pixel_hash, :file_key, :variants] if !can_see_image?
    attributes
  end
end
