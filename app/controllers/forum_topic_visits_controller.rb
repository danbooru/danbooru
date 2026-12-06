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
    @forum_topic_visit = ForumTopicVisit.find_or_initialize_by(user: CurrentUser.user, forum_topic: @forum_topic)
    @forum_topic_visit.update(last_read_at: @forum_topic.updated_at, **permitted_attributes(ForumTopicVisit))

    if !request.format.html?
      respond_with(@forum_topic_visit)
    elsif @forum_topic_visit.errors.any?
      redirect_to forum_topic_path(@forum_topic), notice: @forum_topic_visit.errors.full_messages.join("; ")
    elsif @forum_topic_visit.unread?
      # Go back to the forum, because viewing the topic would mark it as read again.
      redirect_to forum_topics_path, notice: "Topic marked as unread"
    elsif @forum_topic_visit.ignored?
      redirect_to forum_topic_path(@forum_topic), notice: "Topic ignored"
    else
      redirect_to forum_topic_path(@forum_topic), notice: "Topic unignored"
    end
  end
end
