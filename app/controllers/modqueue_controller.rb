# frozen_string_literal: true

class ModqueueController < ApplicationController
  respond_to :html, :json, :xml
  layout "sidebar"

  def index
    authorize :modqueue
    @mode = (params[:mode] == "list") ? "list" : "gallery"
    @order = params.dig(:search, :order) || "modqueue"
    @tags = params.dig(:search, :tags)

    # Get the post IDs first, so searches that count things (e.g. `comment_count:>0` or `order:disapprovals`) only have to
    # count them for posts in the modqueue, not for every post on the site.
    post_ids = Post.available_for_moderation(current_user, search_params.fetch(:modqueue, :unseen)).search(search_params.except(:tags, :order, :modqueue), current_user).pluck(:id)
    post_ids = Post.where(id: post_ids).user_tag_match(@tags, current_user).reorder(nil).pluck("posts.id") if @tags.present?

    posts = Post.where(id: post_ids).includes(:media_asset)
    posts = posts.includes(:vote_by_current_user, :uploader, :approvals, appeals: [:creator], disapprovals: [:user], flags: [:creator]) if request.format.html?
    # Post.search can't add the joins needed by some orders (e.g. `order:disapprovals`), so use user_tag_match instead.
    posts = posts.user_tag_match("order:#{@order}", current_user)

    # Load every post in the modqueue once, and reuse it for the sidebar and the page count instead of searching again.
    @modqueue_posts = posts.distinct.except(:select, :group, :order).load if request.format.html?
    @posts = posts.paginate(params[:page], limit: per_page, max_limit: PostSets::Post::MAX_PER_PAGE, count: @modqueue_posts&.size)

    if request.format.html?
      if @mode == "list"
        @tags_by_name = Tag.where(name: @posts.flat_map(&:tag_array).uniq).index_by(&:name)
        pools = Pool.undeleted.where_array_includes_any(:post_ids, @posts.map(&:id)).to_a
        @pools_by_post_id = @posts.to_h { |post| [post.id, pools.select { it.post_ids.include?(post.id) }] }
      end

      @pending_post_count = @modqueue_posts.count(&:is_pending?)
      @flagged_post_count = @modqueue_posts.count(&:is_flagged?)
      @appealed_post_count = @modqueue_posts.count(&:is_appealed?)
      @rating_counts = @modqueue_posts.map(&:rating).tally
      @disapproval_reasons = PostDisapproval.where(post_id: @modqueue_posts.map(&:id)).where.not(reason: "disinterest").group(:reason).order(count: :desc).distinct.count(:post_id)
      @uploaders = @modqueue_posts.map(&:uploader).tally.sort_by(&:last).reverse.take(20).to_h

      # @new_count = @modqueue_posts.available_for_moderation(current_user, search_params.fetch(:modqueue, :unseen)).count
      # @seen_count = @modqueue_posts.available_for_moderation(current_user, search_params.fetch(:modqueue, :seen)).where(id: current_user.post_disapprovals.select(:post_id)).count

      @tags = RelatedTagCalculator.new.frequent_tags_for_post_relation(Post.where(id: @modqueue_posts.map(&:id)), @modqueue_posts.size).map(&:tag)
      @artist_tags = @tags.select(&:artist?).sort_by(&:overlap_count).reverse.take(10)
      @copyright_tags = @tags.select(&:copyright?).sort_by(&:overlap_count).reverse.take(10)
      @character_tags = @tags.select(&:character?).sort_by(&:overlap_count).reverse.take(10)
    end

    respond_with(@posts)
  end
end
