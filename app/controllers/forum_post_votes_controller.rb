# frozen_string_literal: true

class ForumPostVotesController < ApplicationController
  respond_to :html, :xml, :json, :turbo_stream

  def index
    @forum_post_votes = authorize ForumPostVote.visible(CurrentUser.user).paginated_search(params, count_pages: true)
    @forum_post_votes = @forum_post_votes.includes(:creator, forum_post: [:creator, :topic]) if request.format.html?

    respond_with(@forum_post_votes)
  end

  def show
    @forum_post_vote = authorize ForumPostVote.visible(CurrentUser.user).find(params[:id])
    respond_with(@forum_post_vote)
  end

  def create
    @forum_post = ForumPost.find(params.expect(:forum_post_id))
    @forum_post_vote = authorize ForumPostVote.new(creator: CurrentUser.user, forum_post: @forum_post, **permitted_attributes(ForumPostVote))
    @forum_post_vote.save
    respond_with(@forum_post_vote, notice: "Voted")
  end

  def destroy
    @forum_post_vote = authorize ForumPostVote.find(params[:id])
    @forum_post_vote.destroy
    respond_with(@forum_post_vote, notice: "Unvoted")
  end
end
