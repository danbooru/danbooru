require "test_helper"

class UserFeedbacksControllerTest < ActionDispatch::IntegrationTest
  context "The user feedbacks controller" do
    setup do
      @user = create(:user)
      @critic = create(:gold_user)
      @mod = create(:moderator_user)
      @user_feedback = create(:user_feedback, user: @user, creator: @critic)
    end

    context "new action" do
      should "render" do
        get_auth new_user_feedback_path, @critic, params: { user_feedback: { user_id: @user.id }}
        assert_response :success
        assert_select "#subnav-new[href='#{new_user_feedback_path(user_feedback: { user_id: @user.id })}']"
        assert_select "#subnav-edit", count: 0
      end

      should "ask for the user's name when the user doesn't exist" do
        get_auth new_user_feedback_path(user_feedback: { user_id: 0 }), @critic

        assert_response :success
        assert_select "input[name='user_feedback[user_name]']"
      end
    end

    context "edit action" do
      should "render" do
        get_auth edit_user_feedback_path(@user_feedback), @critic

        assert_response :success
        assert_select "textarea[name='user_feedback[body]']", text: @user_feedback.body
      end
    end

    context "show action" do
      should "allow all users to see undeleted feedbacks" do
        get user_feedback_path(@user_feedback)

        assert_response :success
        assert_select ".prose", text: @user_feedback.body
      end

      should "only link to the edit page for users who can edit the feedback" do
        get_auth user_feedback_path(@user_feedback), @critic
        assert_response :success
        assert_select "#subnav-new[href='#{new_user_feedback_path(user_feedback: { user_id: @user.id })}']"
        assert_select "#subnav-edit[href='#{edit_user_feedback_path(@user_feedback)}']"

        get_auth user_feedback_path(@user_feedback), create(:gold_user)
        assert_response :success
        assert_select "#subnav-new"
        assert_select "#subnav-edit", count: 0

        get_auth user_feedback_path(@user_feedback), @user
        assert_response :success
        assert_select "#subnav-new", count: 0
        assert_select "#subnav-edit", count: 0
      end

      should "not prefill the new feedback link with your own name when viewing your own feedback" do
        feedback = create(:user_feedback, user: @critic, creator: @mod)
        get_auth user_feedback_path(feedback), @critic

        assert_response :success
        assert_select "#subnav-new[href='#{new_user_feedback_path}']"
      end

      should "allow moderators to see deleted feedbacks" do
        @user_feedback = create(:user_feedback, is_deleted: true)
        get_auth user_feedback_path(@user_feedback), @mod

        assert_response :success
        assert_select "body", text: /#{Regexp.escape(@user_feedback.body)}/
      end

      should "not allow members to see deleted feedbacks" do
        @user_feedback = create(:user_feedback, is_deleted: true)
        get_auth user_feedback_path(@user_feedback), @user
        assert_response 403
      end
    end

    context "index action" do
      setup do
        @other_feedback = create(:user_feedback, user: @user, creator: @mod, body: "blah", category: "neutral")
        @unrelated_feedback = create(:user_feedback, is_deleted: true)
      end

      should "return 422 for true/false params that aren't true or false" do
        get user_feedbacks_path, params: { search: { hide_bans: "abc" }}, as: :json
        assert_response 422
        assert_equal("hide_bans must be true or false", response.parsed_body["message"])
      end

      should "list the feedbacks except deleted ones" do
        get_auth user_feedbacks_path, @user

        assert_response :success
        assert_select "#user-feedback-#{@user_feedback.id}"
        assert_select "#user-feedback-#{@other_feedback.id} td", text: /blah/
        assert_select "#user-feedback-#{@unrelated_feedback.id}", count: 0
      end

      should "show moderators deleted feedbacks and links to change them" do
        get_auth user_feedbacks_path, @mod

        assert_response :success
        assert_select "tbody tr", count: 3
        assert_select "select#search_is_deleted"
        assert_select "#subnav-ip-bans"
        assert_select "tr[data-id='#{@unrelated_feedback.id}'] td.status-column", text: "Deleted"
        assert_select "tr[data-id='#{@unrelated_feedback.id}'] a", text: "Undelete"
        assert_select "tr[data-id='#{@user_feedback.id}'] td.status-column", text: ""
        assert_select "tr[data-id='#{@user_feedback.id}'] a", text: "Edit"
        assert_select "tr[data-id='#{@user_feedback.id}'] a", text: "Delete"
      end

      should "only let gold users change their own feedbacks" do
        get_auth user_feedbacks_path, @critic

        assert_response :success
        assert_select "tbody tr", count: 2
        assert_select "select#search_is_deleted", count: 0
        assert_select "#subnav-ip-bans", count: 0
        assert_select "td.status-column", count: 0
        assert_select "tbody a", text: "Edit", count: 1
        assert_select "tr[data-id='#{@user_feedback.id}'] a[href='#{edit_user_feedback_path(@user_feedback)}']", text: "Edit"
      end

      should "not show members any links to give or change feedback" do
        get_auth user_feedbacks_path, @user

        assert_response :success
        assert_select "td.control-column a", count: 0
        assert_select "#subnav-new", count: 0
      end

      should "link to giving feedback to the user being searched for" do
        get_auth user_feedbacks_path(search: { user_id: @user.id }), @critic
        assert_response :success
        assert_select "#subnav-new[href='#{new_user_feedback_path(user_feedback: { user_id: @user.id })}']"

        get_auth user_feedbacks_path, @critic
        assert_response :success
        assert_select "#subnav-new[href='#{new_user_feedback_path}']"
      end

      should "not return more than 200 feedbacks per page in HTML, or 1000 in the API" do
        UserFeedback.insert_all!(Array.new(200) { @user_feedback.attributes.except("id") }) # rubocop:disable Rails/SkipsModelValidations

        get_auth user_feedbacks_path(limit: 1000), @user, as: :json
        assert_response :success
        assert_operator(response.parsed_body.size, :>, 200)

        get_auth user_feedbacks_path(limit: 1000), @user
        assert_response :success
        assert_select "tbody tr", count: 200
      end

      should "only hide feedbacks starting with a ban message when hiding bans" do
        create(:user_feedback, user: @user, body: "Blocked: spam")
        create(:user_feedback, user: @user, body: "Banned 3 days: spam")
        quoting_feedback = create(:user_feedback, user: @user, body: "Their profile says 'Blocked: everyone'")

        get_auth user_feedbacks_path, @user, as: :json, params: { search: { hide_bans: "true" }}

        assert_response :success
        assert_equal([quoting_feedback.id, @other_feedback.id, @user_feedback.id], response.parsed_body.pluck("id"))
      end

      context "as a user" do
        user_feedbacks = respond_to_search.as_user { @user }

        should user_feedbacks.with { [@other_feedback, @user_feedback] }
        should user_feedbacks.search_params(body_matches: "blah").with { @other_feedback }
        should user_feedbacks.search_params(category: "positive").with { @user_feedback }

        should "hide feedback for bans" do
          ban = create(:ban)
          ban_feedback = ban.user.feedback.sole

          get_auth user_feedbacks_path, @user, as: :json
          assert_equal([ban_feedback.id, @other_feedback.id, @user_feedback.id], response.parsed_body.pluck("id"))

          get_auth user_feedbacks_path(search: { hide_bans: true }), @user, as: :json
          assert_equal([@other_feedback.id, @user_feedback.id], response.parsed_body.pluck("id"))
        end

        should user_feedbacks.search_params(is_deleted: "true").with { [] }

        should user_feedbacks.search_params(creator_name: -> { @critic.name }).with { @user_feedback }
        should user_feedbacks.search_params(creator_id: -> { @mod.id }).with { @other_feedback }
        should user_feedbacks.search_params(creator: { level: User::Levels::GOLD }).with { @user_feedback }
      end

      context "as a moderator" do
        user_feedbacks = respond_to_search.as_user { @mod }

        should user_feedbacks.with { [@unrelated_feedback, @other_feedback, @user_feedback] }
        should user_feedbacks.search_params(is_deleted: "true").with { @unrelated_feedback }
        should user_feedbacks.search_params(user_name: -> { @user.name }).with { [@other_feedback, @user_feedback] }
      end
    end

    context "create action" do
      should "allow gold users to create positive feedbacks" do
        assert_difference("UserFeedback.count", 1) do
          post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "positive", user_name: @user.name, body: "xxx" }}
          assert_response :redirect
        end

        assert_equal("positive", UserFeedback.last.category)
      end

      should "return an error for a user ID that isn't a whole number" do
        assert_no_difference("UserFeedback.count") do
          post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "positive", user_id: "#{@user.id}abc", body: "xxx" }}, as: :json
        end

        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "user"))
      end

      should "allow gold users to create neutral feedbacks" do
        assert_difference("UserFeedback.count", 1) do
          post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "neutral", user_name: @user.name, body: "xxx" }}
          assert_response :redirect
        end

        assert_equal("neutral", UserFeedback.last.category)
      end

      should "allow gold users to create negative feedbacks" do
        assert_difference("UserFeedback.count", 1) do
          post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "negative", user_name: @user.name, body: "xxx" }}
          assert_response :redirect
        end

        assert_equal("negative", UserFeedback.last.category)
      end

      should "tell users how to appeal negative feedbacks" do
        post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "neutral", user_name: @user.name, body: "xxx" }}
        assert_no_match(/You can appeal this feedback/, Dmail.last.body)

        post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "negative", user_name: @user.name, body: "xxx" }}
        assert_match(/You can appeal this feedback/, Dmail.last.body)
      end

      should "not allow users to create feedbacks for themselves" do
        assert_no_difference("UserFeedback.count") do
          post_auth user_feedbacks_path, @critic, params: { user_feedback: { user_id: @critic.id, category: "positive", body: "xxx" }}
          assert_response 403
        end
      end

      should "not allow members to create feedbacks" do
        assert_no_difference("UserFeedback.count") do
          post_auth user_feedbacks_path, @user, params: { user_feedback: { user_id: @critic.id, category: "positive", body: "xxx" }}
          assert_response 403
        end
      end

      should "let moderators give more feedbacks at once than other users" do
        post_auth user_feedbacks_path, @critic, params: { user_feedback: { category: "positive", user_name: @user.name, body: "xxx" }}
        assert_rate_limit("user_feedbacks:write", per_minute: 1, burst: 5)

        post_auth user_feedbacks_path, @mod, params: { user_feedback: { category: "positive", user_name: @user.name, body: "xxx" }}
        assert_rate_limit("user_feedbacks:write", per_minute: 1, burst: 60)
      end

      should "show the form again with an error when the user doesn't exist" do
        assert_no_difference("UserFeedback.count") do
          post_auth user_feedbacks_path, @critic, params: { user_feedback: { user_id: 0, category: "positive", body: "good" }}
          assert_select "textarea[name='user_feedback[body]']", text: /good/
          assert_select "#page", text: /User must exist/

          post_auth user_feedbacks_path(format: :json), @critic, params: { user_feedback: { user_id: 0, category: "positive", body: "good" }}
          assert_response 422
          assert_equal(["must exist"], response.parsed_body.dig("errors", "user"))
        end
      end

      should "save the feedback when it embeds an SFW post" do
        user = create(:user)
        post = create(:post, rating: "g")
        post_auth user_feedbacks_path, @mod, params: { user_feedback: { category: "negative", user_name: user.name, body: "Don't post this:\n\n!post ##{post.id}" }}

        assert_equal(1, user.feedback.count)
        assert_equal(1, user.dmails.count)
      end
    end

    context "update action" do
      should "allow updating undeleted feedbacks" do
        put_auth user_feedback_path(@user_feedback), @critic, params: { user_feedback: { category: "positive" }}

        assert_redirected_to(@user_feedback)
        assert_equal("positive", @user_feedback.reload.category)
        assert_equal(0, ModAction.count)
      end

      should "not allow updating deleted feedbacks" do
        @user_feedback = create(:user_feedback, user: @user, creator: @critic, is_deleted: true)
        put_auth user_feedback_path(@user_feedback), @critic, params: { user_feedback: { body: "test" }}

        assert_response 403
      end

      should "not allow updating feedbacks given by other users" do
        put_auth user_feedback_path(@user_feedback), create(:gold_user), params: { user_feedback: { body: "xyz" }}

        assert_response 403
        assert_not_equal("xyz", @user_feedback.reload.body)
      end

      should "allow deleting feedbacks given to others" do
        put_auth user_feedback_path(@user_feedback), @critic, params: { user_feedback: { is_deleted: true }}

        assert_response :redirect
        assert_equal(true, @user_feedback.reload.is_deleted)
        assert_equal(0, ModAction.count)
      end

      context "by a moderator" do
        should "allow updating feedbacks given to other users" do
          put_auth user_feedback_path(@user_feedback), @mod, params: { user_feedback: { body: "blah" }}

          assert_redirected_to @user_feedback
          assert_equal("blah", @user_feedback.reload.body)
          assert_match(%r{updated user feedback for "#{@user.name}":/users/#{@user.id}}, ModAction.last.description)
          assert_equal("user_feedback_update", ModAction.last.category)
          assert_equal(@user, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end

        should "allow deleting feedbacks given to other users" do
          put_auth user_feedback_path(@user_feedback), @mod, params: { user_feedback: { is_deleted: "true" }}

          assert_redirected_to @user_feedback
          assert(@user_feedback.reload.is_deleted?)
          assert_match(%r{deleted user feedback for "#{@user.name}":/users/#{@user.id}}, ModAction.last.description)
          assert_equal("user_feedback_delete", ModAction.last.category)
          assert_equal(@user, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
        end

        should "not allow updating feedbacks given to themselves" do
          @user_feedback = create(:user_feedback, user: @mod, creator: @mod)
          put_auth user_feedback_path(@user_feedback), @mod, params: { id: @user_feedback.id, user_feedback: { is_deleted: "true" }}

          assert_response 403
          assert_equal(false, @user_feedback.reload.is_deleted?)
        end
      end
    end
  end
end
