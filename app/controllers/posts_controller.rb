# frozen_string_literal: true

class PostsController < ApplicationController
  respond_to :html, :xml, :json, :js
  layout "sidebar"

  before_action :log_search_query, only: :index
  after_action :log_search_count, only: :index, if: -> { request.format.html? && response.successful? }

  def index
    if params[:md5].present?
      @post = authorize Post.find_by!(md5: params[:md5].to_s.downcase)
      respond_with(@post) do |format|
        format.html { redirect_to(@post) }
      end
    elsif params[:random].to_s.truthy?
      query = "#{post_set.normalized_query} random:#{post_set.per_page}".strip
      authorize Post
      redirect_to posts_path(tags: query, page: params[:page], limit: params[:limit], format: request.format.symbol)
    else
      authorize Post
      @posts = post_set.posts
      raise PageRemovedError if request.format.html? && post_set.banned_artist?
      @tags_by_name = Tag.where(name: @posts.flat_map(&:tag_array).uniq).index_by(&:name) if request.format.atom?

      respond_with(@posts) do |format|
        format.atom
      end
    end
  end

  def show
    @post = authorize Post.eager_load(:uploader, :media_asset).find(params[:id])
    raise PageRemovedError if request.format.html? && !request.variant.tooltip? && @post.banblocked?(current_user)

    if request.format.html?
      include_deleted = @post.is_deleted? || (@post.parent_id.present? && @post.parent.is_deleted?) || current_user.show_deleted_children?
      @sibling_posts = @post.parent.present? ? @post.parent.children : Post.none
      @sibling_posts = @sibling_posts.undeleted unless include_deleted
      @sibling_posts = @sibling_posts.includes(:media_asset)

      @child_posts = @post.children
      @child_posts = @child_posts.undeleted unless include_deleted
      @child_posts = @child_posts.includes(:media_asset)
    end

    respond_with(@post) do |format|
      format.html.tooltip { render layout: false }
    end
  end

  def show_seq
    authorize Post
    q = params.expect(:q).to_s if params[:q].present?
    context = PostSearchContext.new(params.merge(q: q, tags: tags_param))
    if context.post_id
      redirect_to(post_path(context.post_id, q: q))
    else
      redirect_to(post_path(params[:id], q: q))
    end
  end

  def create
    @upload_media_asset = UploadMediaAsset.find(params.expect(:upload_media_asset_id))
    @post = authorize Post.new_from_upload(@upload_media_asset, **permitted_attributes(Post).to_h.symbolize_keys)
    @post.save_if_unique(:md5)

    if @post.errors.none?
      notice = @post.warnings.full_messages.join(".\n \n") if @post.warnings.any?
      respond_with(@post, notice: notice)
    elsif @post.errors.of_kind?(:md5, :taken)
      @original_post = Post.find_by!(md5: @post.md5)

      # Don't let users edit posts they can't see, so they can't make them visible by removing restricted tags or changing the rating.
      @original_post.with_lock do
        if policy(@original_post).update?
          if @original_post.update(rating: @post.rating.presence || @original_post.rating, parent_id: @post.parent_id || @original_post.parent_id, tag_string: "#{@original_post.tag_string} #{params.dig(:post, :tag_string)}")
            flash[:notice] = ["Duplicate of post ##{@original_post.id}; merging tags", *@original_post.warnings.full_messages].join(".\n \n")
          else
            flash[:notice] = "Duplicate of post ##{@original_post.id}; couldn't merge tags: #{@original_post.errors.full_messages.join("; ")}"
            raise ActiveRecord::Rollback
          end
        else
          flash[:notice] = "Duplicate of post ##{@original_post.id}"
        end
      end

      redirect_to @original_post
    else
      @post.tag_string = params.dig(:post, :tag_string) # Preserve original tag string on validation error
      respond_with(@post, render: { template: "upload_media_assets/show" })
    end
  end

  def update
    @post = Post.find(params[:id])
    @post.with_lock do
      authorize @post
      @post.update(permitted_attributes(@post)) || raise(ActiveRecord::Rollback)
    end
    respond_with_post_after_update(@post)
  end

  def destroy
    @post = authorize Post.find(params[:id])

    if params[:commit] == "Delete"
      move_favorites = params.dig(:post, :move_favorites).to_s.truthy?
      @post.delete!(params.dig(:post, :reason), move_favorites: move_favorites, user: current_user)
      flash[:notice] = "Post deleted" if @post.errors.empty?
    end

    respond_with_post_after_update(@post)
  end

  def revert
    @post = authorize Post.find(params[:id])
    @version = @post.versions.find(params.expect(:version_id))
    @post.with_lock do
      authorize @post
      @post.revert_to(@version, attributes: policy(@post).permitted_attributes_for_update) || raise(ActiveRecord::Rollback)
    end

    respond_with(@post) do |format|
      format.html { redirect_to @post }
    end
  end

  def copy_notes
    @post = Post.find(params[:id])
    @other_post = Post.find(params.expect(:other_post_id))
    @other_post.with_lock do
      authorize @other_post
      @post.copy_notes_to(@other_post)
    end

    if @post.errors.any?
      @error_message = @post.errors.full_messages.join("; ")
      render json: { success: false, reason: @error_message }.to_json, status: 400
    else
      head 204
    end
  end

  def random
    @post = Post.user_tag_match(tags_param).random(1).take
    authorize @post, policy_class: PostPolicy

    raise ActiveRecord::RecordNotFound if @post.nil?
    respond_with(@post) do |format|
      format.html { redirect_to post_path(@post, q: tags_param) }
    end
  end

  def mark_as_translated
    @post = Post.find(params[:id])
    @post.with_lock do
      authorize @post
      @post.mark_as_translated(params.expect(post: [:check_translation, :partially_translated])) || raise(ActiveRecord::Rollback)
    end
    respond_with_post_after_update(@post)
  end

  private

  # Not `params.expect(:tags) if params[:tags].present?`, because `?tags[]` is blank, so
  # it would be treated like a missing param and match every post.
  def tags_param #: String?
    tags = params[:tags]
    raise ActionController::BadRequest, "tags parameter must be a string" unless tags.nil? || tags.is_a?(String)

    tags
  end

  def post_set
    @post_set ||= PostSets::Post.new(tags_param, params[:page], params[:limit].presence, user: current_user, format: request.format.symbol, show_votes: show_votes?)
  end

  def log_search_query
    DanbooruLogger.add_attributes("search", {
      query: post_set.normalized_query.to_s,
      page: post_set.current_page,
      limit: post_set.per_page,
      tag_count: post_set.post_query.tag_names.length,
      metatag_count: post_set.post_query.metatags.length,
    })
  end

  def log_search_count
    DanbooruLogger.add_attributes("search", { count: post_set.post_count })
  end

  def respond_with_post_after_update(post)
    respond_with(post) do |format|
      format.html do
        if post.warnings.any?
          flash[:notice] = post.warnings.full_messages.join(".\n \n")
        end

        if post.errors.any?
          flash[:notice] = post.errors.full_messages.join("; ")
        end

        redirect_to post_path(post, { q: params[:q] }.compact_blank)
      end

      format.json do
        if post.errors.any?
          render json: { errors: post.errors }, status: 422
        else
          render json: post.to_json
        end
      end
    end
  end
end
