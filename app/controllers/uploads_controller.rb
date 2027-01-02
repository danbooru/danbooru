# frozen_string_literal: true

class UploadsController < ApplicationController
  respond_to :html, :xml, :json
  respond_to :js, except: :show

  def index
    @mode = params.fetch(:mode, "gallery")
    user = User.find(params.expect(:user_id)) if params[:user_id]

    @defaults = {} #: Hash[Symbol, untyped]
    @defaults[:uploader_id] = user&.id
    @defaults[:status] = "completed" if request.format.html?

    @uploads = authorize Upload.visible(current_user).paginated_search(params, limit: per_page, max_limit: PostSets::Post::MAX_PER_PAGE, count_pages: true, defaults: @defaults)
    if request.format.html?
      @uploads = @uploads.includes(:uploader, :posts, upload_media_assets: :media_asset)
    else
      @uploads = @uploads.includes(upload_media_assets: { media_asset: [:post, :replaced_posts] })
    end

    respond_with(@uploads, include: { upload_media_assets: { include: :media_asset }})
  end

  def show
    @upload = authorize Upload.find(params[:id])

    if request.format.html? && @upload.media_asset_count == 1 && @upload.media_assets.first&.post.present?
      flash[:notice] = "Duplicate of post ##{@upload.media_assets.first.post.id}"
      redirect_to @upload.media_assets.first.post
    elsif request.format.html? && @upload.media_asset_count > 1
      redirect_to [@upload, UploadMediaAsset]
    elsif request.format.html? && @upload.media_asset_count == 1
      @upload_media_asset = @upload.upload_media_assets.first
      @post = Post.new_from_upload(@upload_media_asset, add_artist_tag: true, source: @upload_media_asset.canonical_url, **permitted_attributes(Post).to_h.symbolize_keys)
      respond_with(@upload)
    else
      respond_with(@upload, include: { upload_media_assets: { include: { media_asset: { include: :post }}}})
    end
  end

  def new
    @upload = authorize Upload.new(uploader: current_user, source: params[:url], referer_url: params[:ref], **permitted_attributes(Upload))
    respond_with(@upload)
  end

  def create
    @upload = authorize Upload.new(uploader: current_user, **permitted_attributes(Upload))
    @upload.save
    respond_with(@upload, include: { upload_media_assets: { include: { media_asset: { include: :post }}}})
  end
end
