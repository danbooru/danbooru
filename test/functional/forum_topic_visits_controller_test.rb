require "test_helper"

class ForumTopicVisitsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = create(:user)
    @visit = as(@user) { create(:forum_topic_visit, user: @user) }
    @mod_user = create(:moderator_user)
    @mod_visit = as(@mod_user) { create(:forum_topic_visit, user: @mod_user) }
  end

  context "index action" do
    should "work for json responses" do
      get_auth forum_topic_visits_path, @user, as: :json

      assert_equal([@visit.id], response.parsed_body.pluck("id"))
      assert_response :success
    end

    should "only show the current user's forum topic visits to other users" do
      get_auth forum_topic_visits_path, @mod_user, as: :json

      assert_response :success
      assert_equal([@mod_visit.id], response.parsed_body.pluck("id"))
    end

    should "show all forum topic visits to a superadmin" do
      get_auth forum_topic_visits_path, create(:superadmin_user), as: :json

      assert_response :success
      assert_equal([@mod_visit.id, @visit.id], response.parsed_body.pluck("id"))
    end

    should "search visits by status" do
      ignored_visit = create(:forum_topic_visit, user: @user, status: :ignored)
      get_auth forum_topic_visits_path, @user, params: { search: { status: "ignored" }}, as: :json

      assert_response :success
      assert_equal([ignored_visit.id], response.parsed_body.pluck("id"))
    end
  end

  context "update action" do
    setup do
      @topic = create(:forum_topic, updated_at: 2.days.ago)
    end

    should "mark a topic as unread and return to the forum" do
      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "unread" }}

      assert_redirected_to(forum_topics_path)
      assert_equal("unread", ForumTopicVisit.find_by!(user: @user, forum_topic: @topic).status)
    end

    should "ignore a topic and return to the topic" do
      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "ignored" }}

      assert_redirected_to(forum_topic_path(@topic))
      assert_equal("ignored", ForumTopicVisit.find_by!(user: @user, forum_topic: @topic).status)
    end

    should "unignore a topic" do
      visit = create(:forum_topic_visit, user: @user, forum_topic: @topic, last_read_at: 3.days.ago, status: :ignored)

      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "normal" }}

      assert_redirected_to(forum_topic_path(@topic))
      assert_equal("normal", visit.reload.status)
      assert_equal(@topic.updated_at.to_i, visit.last_read_at.to_i)
    end

    should "work for json requests" do
      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "ignored" }}, as: :json

      assert_response :success
      assert_equal("ignored", ForumTopicVisit.find_by!(user: @user, forum_topic: @topic).status)
    end

    should "not allow anonymous users to change visits" do
      put forum_topic_visit_path(@topic), params: { forum_topic_visit: { status: "ignored" }}

      assert_response 403
      assert_equal(false, ForumTopicVisit.exists?(forum_topic: @topic))
    end

    should "not allow users to change visits for topics they can't see" do
      @topic.update!(min_level: User::Levels::MODERATOR, updater: @mod_user)

      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "ignored" }}

      assert_response 404
      assert_equal(false, ForumTopicVisit.exists?(forum_topic: @topic))
    end

    should "return an error for an invalid status" do
      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "foo" }}, as: :json

      assert_response 422
      assert_equal(false, ForumTopicVisit.exists?(forum_topic: @topic))
    end

    should "return an error for an invalid status for html requests" do
      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: "foo" }}

      assert_redirected_to(forum_topic_path(@topic))
      assert_equal(false, ForumTopicVisit.exists?(forum_topic: @topic))
    end

    should "reject a status that is an array or a hash" do
      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: ["ignored"] }}, as: :json
      assert_response 403

      put_auth forum_topic_visit_path(@topic), @user, params: { forum_topic_visit: { status: { x: "ignored" }}}, as: :json
      assert_response 403

      assert_equal(false, ForumTopicVisit.exists?(forum_topic: @topic))
    end
  end
end
