# frozen_string_literal: true

class UploadMediaAssetPolicy < ApplicationPolicy
  alias_method :upload_media_asset, :record

  def show?
    current_user.is_moderator? || upload_media_asset.upload.uploader_id == current_user.id
  end

  def visible(relation)
    if current_user.is_moderator?
      relation
    elsif current_user.is_anonymous?
      relation.none
    else
      relation.where(user: current_user)
    end
  end

  def searchable_attributes
    %i[id created_at updated_at status source_url page_url error upload media_asset post]
  end
end
