# frozen_string_literal: true

class FavoritesController < ApplicationController
  respond_to :js, :json, :html, :xml

  def index
    user_name = search_param(:user_name)
    post_id = params[:post_id] ? params.expect(:post_id) : search_param(:post_id)
    @post = (params[:post_id] || request.variant.tooltip?) ? Post.find(post_id) : Post.find_by(id: post_id)
    @user = params[:user_id] ? User.find(params.expect(:user_id)) : User.find_by(id: search_param(:user_id))
    @user = User.find_by_name(user_name) if user_name

    @favorites = authorize Favorite.visible(current_user).paginated_search(params, defaults: { post_id: @post&.id, user_id: @user&.id })

    if request.format.html? && request.variant.empty?
      @favorites = @favorites.includes(:user, post: [:uploader, :media_asset])
      @tags_by_name = Tag.where(name: @favorites.flat_map { it.post.tag_array }.uniq).index_by(&:name) if @post.nil?
    end

    respond_with(@favorites) do |format|
      format.html.tooltip { render layout: false }
    end
  end

  def create
    @favorite = authorize Favorite.new(post: Post.find(params.expect(:post_id)), user: current_user)
    @favorite.save
    @post = @favorite.post.reload

    respond_with(@post, notice: "You have favorited this post")
  end

  def destroy
    @favorite = authorize Favorite.find_by!(post_id: params[:id], user: current_user)
    @favorite.destroy
    @post = @favorite.post.reload

    respond_with(@post, notice: "You have unfavorited this post")
  end
end
