# frozen_string_literal: true

class ForumTopicVisitsController < ApplicationController
  respond_to :xml, :json
  respond_to :html, only: [:update]

  def index
    @forum_topic_visits = authorize ForumTopicVisit.visible(CurrentUser.user).paginated_search(params)
    respond_with(@forum_topic_visits)
  end

  def update
    authorize ForumTopicVisit
    @forum_topic = ForumTopic.visible(CurrentUser.user).find(params.expect(:forum_topic_id))
    status = params.expect(forum_topic_visit: [:status]).require(:status)
    attributes = { last_read_at: @forum_topic.updated_at, **permitted_attributes(ForumTopicVisit) }
    @forum_topic_visit = ForumTopicVisit.find_by(user: CurrentUser.user, forum_topic: @forum_topic)
    @forum_topic_visit ||= ForumTopicVisit.create_or_find_by(user: CurrentUser.user, forum_topic: @forum_topic) { |visit| visit.assign_attributes(attributes) }
    old_status = @forum_topic_visit.status
    @forum_topic_visit.locked_update(**attributes) if @forum_topic_visit.persisted?

    if !request.format.html?
      respond_with(@forum_topic_visit)
    elsif @forum_topic_visit.errors.any?
      redirect_to forum_topic_path(@forum_topic), notice: @forum_topic_visit.errors.full_messages.join("; ")
    elsif status == "unread"
      # Go back to the forum, because viewing the topic would mark it as read again.
      redirect_to forum_topics_path, notice: "Topic marked as unread"
    elsif status == "ignored"
      redirect_to forum_topic_path(@forum_topic), notice: "Topic ignored"
    elsif old_status == "ignored"
      redirect_to forum_topic_path(@forum_topic), notice: "Topic unignored"
    else
      redirect_to forum_topic_path(@forum_topic), notice: "Topic marked as read"
    end
  end
end
