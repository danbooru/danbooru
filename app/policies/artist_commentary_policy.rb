# frozen_string_literal: true

class ArtistCommentaryPolicy < ApplicationPolicy
  alias_method :artist_commentary, :record

  def create_or_update?
    unbanned? && !artist_commentary.post&.banblocked?(current_user)
  end

  def revert?
    create_or_update?
  end

  def rate_limit_for_write(**_options)
    if artist_commentary.invalid?
      { action: "artist_commentaries:write:invalid", rate: 1.0 / 1.second, burst: 1 }
    elsif current_user.artist_commentary_versions.exists?(post: artist_commentary.post, created_at: 1.hour.ago..)
      { action: "artist_commentaries:write:artist-commentary-#{artist_commentary.id}", rate: 4.0 / 1.minute, burst: 10 } # 240 per hour, 250 in first hour
    elsif current_user.is_builder?
      { action: "artist_commentaries:write", rate: 24.0 / 1.minute, burst: 60 } # 1440 per hour, 1500 in first hour
    elsif current_user.artist_commentary_versions.exists?(created_at: ..24.hours.ago)
      { action: "artist_commentaries:write", rate: 4.0 / 1.minute, burst: 30 } # 240 per hour, 300 in first hour
    else
      { action: "artist_commentaries:write", rate: 1.0 / 1.minute, burst: 20 } # 60 per hour, 80 in first hour
    end
  end

  def permitted_attributes
    %i[
      original_description original_title
      translated_description translated_title
      commentary_tags
    ]
  end

  def searchable_attributes
    %i[id created_at updated_at original_title original_description translated_title translated_description post]
  end
end
