# frozen_string_literal: true

class MediaMetadataController < ApplicationController
  respond_to :json, :xml

  def index
    @media_metadata = authorize MediaMetadata.visible(current_user).paginated_search(params, count_pages: true)
    respond_with(@media_metadata)
  end
end
