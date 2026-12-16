# frozen_string_literal: true

class PostVotesController < ApplicationController
  respond_to :js, :json, :xml, :html

  def index
    @post_votes = authorize PostVote.visible(CurrentUser.user).paginated_search(params)

    if request.format.html?
      @post_votes = @post_votes.includes(:user, post: [:uploader, :media_asset])
      @tags_by_name = Tag.where(name: @post_votes.flat_map { it.post.tag_array }.uniq).index_by(&:name) if request.variant.empty?
      @post = Post.find(params.dig(:search, :post_id)) if params.dig(:search, :post_id).present? && request.variant.tooltip?
    end

    respond_with(@post_votes) do |format|
      format.html.tooltip { render layout: false }
    end
  end

  def show
    @post_vote = authorize PostVote.find(params[:id])
    respond_with(@post_vote)
  end

  def create
    @post_vote = authorize PostVote.new(post: Post.find(params.expect(:post_id)), score: params.expect(:score), user: CurrentUser.user)
    @post_vote.save
    @post = @post_vote.post.reload if request.format.js?

    respond_with(@post_vote)
  end

  def destroy
    @post_vote = authorize PostVote.find(params.expect(:id))

    @post_vote.post.with_lock do
      @post_vote.locked_update(is_deleted: true, updater: CurrentUser.user)
    end

    @post = @post_vote.post.reload if request.format.js?

    respond_with(@post_vote)
  end
end
