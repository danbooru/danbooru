# frozen_string_literal: true

class CommentVotesController < ApplicationController
  respond_to :js, :json, :xml, :html

  def index
    @comment_votes = authorize CommentVote.visible(current_user).paginated_search(params, count_pages: true)
    @comment_votes = @comment_votes.includes(:user, comment: [:creator, { post: [:uploader, :media_asset] }]) if request.format.html?

    if request.variant.tooltip?
      comment_id = params[:comment_id] ? params.expect(:comment_id) : search_param(:comment_id)
      @comment = authorize Comment.find(comment_id), :can_see_score?
    end

    respond_with(@comment_votes) do |format|
      format.html.tooltip { render layout: false }
    end
  end

  def show
    @comment_vote = authorize CommentVote.find(params[:id])
    respond_with(@comment_vote)
  end

  def create
    @comment = Comment.find(params[:comment_id])

    @comment.with_lock do
      @comment_vote = authorize CommentVote.new(comment: @comment, score: params.expect(:score), user: current_user)

      @comment_vote.save
    end

    respond_with(@comment_vote)
  end

  def destroy
    @comment_vote = authorize CommentVote.find(params.expect(:id))

    # Lock the comment before the vote, like `create` does, so they can't deadlock.
    @comment_vote.comment.with_lock do
      @comment_vote.locked_update(is_deleted: true, updater: current_user)
    end

    respond_with(@comment_vote)
  end
end
