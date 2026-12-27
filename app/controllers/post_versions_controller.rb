# frozen_string_literal: true

class PostVersionsController < ApplicationController
  before_action :check_availabililty
  respond_to :html, :xml, :json
  respond_to :js, only: [:undo]

  helper_method :uploader_name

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
      raise ActiveRecord::Rollback if @post_version.errors.any?
    end

    respond_with(@post_version) do |format|
      format.html { redirect_to post_versions_path(search: { post_id: @post_version.post_id }) }
    end
  end

  private

  # The uploader to show in the search form. `search[uploader_name]` is the old form of `search[post][uploader_name]`.
  def uploader_name
    post_params = search_params[:post]
    name = post_params[:uploader_name] if post_params.is_a?(ActionController::Parameters)
    name || search_params[:uploader_name]
  end

  def check_availabililty
    return if PostVersion.enabled?
    raise NotImplementedError, "Archive service is not configured. Post versions are not saved."
  end
end
