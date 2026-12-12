# frozen_string_literal: true

class PostVersionsController < ApplicationController
  respond_to :html, :xml, :json
  respond_to :js, only: [:undo]

  def index
    @post_versions = authorize PostVersion.paginated_search(params, count_pages: params.dig(:search, :post_id).present?)

    if request.format.html?
      @post_versions = @post_versions.includes(:updater, post: [:uploader, :media_asset, :versions])
      tag_names = @post_versions.map(&:tag_array).select { it.size <= PostVersion::MAX_DISPLAY_TAGS }.flatten.uniq
      @tags_by_name = Tag.where(name: tag_names).index_by(&:name)
    else
      @post_versions = @post_versions.includes(post: :versions)
    end

    respond_with(@post_versions)
  end

  def search
    authorize PostVersion
  end

  def undo
    @post_version = authorize PostVersion.find(params[:id])
    @post_version.post.with_lock do
      authorize @post_version
      @post_version.undo!
    end

    respond_with(@post_version, location: post_versions_path(search: { post_id: @post_version.post_id }))
  end
end
