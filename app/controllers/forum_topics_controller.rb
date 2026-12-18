# frozen_string_literal: true

class ForumTopicsController < ApplicationController
  respond_to :html, :xml, :json
  respond_to :atom, only: [:index, :show]

  before_action :normalize_search, only: :index
  before_action if: -> { request.format.html? && !Danbooru.config.forum_enabled?.to_s.truthy? } do
    redirect_to root_path
  end

  def index
    if request.format.html?
      limit = params.fetch(:limit, 40)
      @forum_topics = authorize ForumTopic.visible(CurrentUser.user).paginated_search(params, limit: limit, defaults: { order: "sticky", is_deleted: "false" })
    else
      @forum_topics = authorize ForumTopic.visible(CurrentUser.user).paginated_search(params)
    end

    if request.format.atom?
      @forum_topics = @forum_topics.includes(:creator, :original_post)
    elsif request.format.html?
      @forum_topics = @forum_topics.includes(:creator, :updater, :forum_topic_visit_by_current_user, :bulk_update_requests)
    end

    respond_with(@forum_topics)
  end

  def show
    @forum_topic = authorize ForumTopic.find(params[:id])

    if request.format.html?
      @forum_topic.mark_as_read!(CurrentUser.user)
    end

    @forum_posts = @forum_topic.forum_posts.order(id: :asc).paginate(params[:page], limit: params[:limit], max_limit: 200, page_limit: 5_000)

    if request.format.atom?
      @forum_posts = @forum_posts.includes(:creator).reverse_order.load.select { |forum_post| policy(forum_post).show? }
    end

    respond_with(@forum_topic)
  end

  def new
    @forum_topic = authorize ForumTopic.new
    @forum_topic.original_post = ForumPost.new
    respond_with(@forum_topic)
  end

  def edit
    @forum_topic = authorize ForumTopic.find(params[:id])
    respond_with(@forum_topic)
  end

  def create
    @forum_topic = authorize ForumTopic.new(permitted_attributes(ForumTopic).merge(
      creator: CurrentUser.user,
      original_post_attributes: original_post_params.merge(creator: CurrentUser.user),
    ))
    @forum_topic.save

    respond_with(@forum_topic)
  end

  def update
    @forum_topic = authorize ForumTopic.find(params[:id])
    attributes = permitted_attributes(@forum_topic)
    if original_post_params.blank?
      attributes.delete(:original_post_attributes)
    else
      original_post_id = original_post_params[:id].presence || @forum_topic.original_post&.id
      attributes[:original_post_attributes] = original_post_params.merge(id: original_post_id, updater: CurrentUser.user)
    end

    @forum_topic.assign_attributes(updater: CurrentUser.user, **attributes)
    authorize @forum_topic
    @forum_topic.save
    respond_with(@forum_topic)
  end

  def destroy
    @forum_topic = authorize ForumTopic.find(params[:id])
    @forum_topic.soft_delete!(updater: CurrentUser.user)

    respond_with(@forum_topic, notice: "Topic deleted")
  end

  def undelete
    @forum_topic = authorize ForumTopic.find(params[:id])
    @forum_topic.undelete!(updater: CurrentUser.user)

    respond_with(@forum_topic, notice: "Topic undeleted")
  end

  def mark_all_as_read
    authorize ForumTopic
    CurrentUser.user.update(last_forum_read_at: Time.zone.now)
    ForumTopicVisit.prune!(CurrentUser.user)
    redirect_to forum_topics_path, notice: "All topics marked as read"
  end

  private

  def original_post_params
    if params.dig(:forum_topic, :original_post_attributes).blank?
      {}
    else
      params.expect(forum_topic: { original_post_attributes: [:id, :body] }).require(:original_post_attributes)
    end
  end

  def normalize_search
    super

    if params[:title_matches]
      params[:search] ||= {}
      params[:search][:title_matches] = params.delete(:title_matches)
    end

    if params[:title]
      params[:search] ||= {}
      params[:search][:title] = params.delete(:title)
    end
  end
end
