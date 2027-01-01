# frozen_string_literal: true

class PostReplacementsController < ApplicationController
  respond_to :html, :xml, :json, :js

  def index
    search_params[:post_id] = Post.find(params.expect(:post_id)).id if params[:post_id]
    @post_replacements = authorize PostReplacement.paginated_search(params)
    if request.format.html?
      @post_replacements = @post_replacements.includes(:creator, :old_media_asset, :media_asset, post: [:uploader, :media_asset])
    else
      @post_replacements = @post_replacements.includes(:post)
    end

    respond_with(@post_replacements)
  end

  def show
    @post_replacement = authorize PostReplacement.find(params[:id])

    respond_with(@post_replacement) do |format|
      format.html { redirect_to post_replacements_path(search: { id: @post_replacement.id }) }
    end
  end

  def new
    @post_replacement = authorize PostReplacement.new(post: Post.find(params.expect(:post_id)), **permitted_attributes(PostReplacement))
    respond_with(@post_replacement)
  end

  def create
    @post_replacement = authorize PostReplacement.new(creator: current_user, post: Post.find(params.expect(:post_id)), **permitted_attributes(PostReplacement))
    @post_replacement.save

    respond_with(@post_replacement, notice: "Post replaced") do |format|
      format.html { redirect_to @post_replacement.post }
    end
  end
end
