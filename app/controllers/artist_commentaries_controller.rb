# frozen_string_literal: true

class ArtistCommentariesController < ApplicationController
  respond_to :html, :xml, :json, :js

  def index
    @commentaries = authorize ArtistCommentary.paginated_search(params, max_limit: request.format.html? ? 200 : 1_000)
    @commentaries = @commentaries.includes(post: [:uploader, :media_asset]) if request.format.html?

    respond_with(@commentaries)
  end

  def show
    if params[:id]
      @commentary = authorize ArtistCommentary.find(params.expect(:id))
    else
      @commentary = authorize ArtistCommentary.find_by_post_id!(params[:post_id])
    end

    respond_with(@commentary) do |format|
      format.html { redirect_to post_path(@commentary.post) }
    end
  end

  def edit
    @post = Post.visible(current_user).find(params.expect(:post_id))
    @artist_commentary = @post.artist_commentary || ArtistCommentary.new(post: @post)
    authorize(@artist_commentary, :create_or_update?)
    respond_to do |format|
      format.html
      format.js
    end
  end

  def create_or_update
    post_id = params[:artist_commentary]&.delete(:post_id) || params[:post_id]
    raise ActionController::BadRequest, "post_id parameter must be a string or an integer" unless post_id.nil? || post_id.is_a?(String) || post_id.is_a?(Integer)

    @post = Post.find(post_id.to_s)
    @artist_commentary = ArtistCommentary.find_or_initialize_by(post: @post)
    @artist_commentary.attributes = permitted_attributes(@artist_commentary)
    authorize(@artist_commentary).save

    respond_with(@artist_commentary)
  end

  def revert
    @artist_commentary = authorize ArtistCommentary.find_by_post_id!(params[:id])
    @version = @artist_commentary.versions.find(params.expect(:version_id))
    @artist_commentary.revert_to(@version, attributes: policy(@artist_commentary).permitted_attributes_for_update)

    respond_with(@artist_commentary) do |format|
      format.html { redirect_to @artist_commentary.post }
    end
  end
end
