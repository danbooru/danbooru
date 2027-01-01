require "test_helper"

class ForumPostVotesControllerTest < ActionDispatch::IntegrationTest
  context "The forum post votes controller" do
    setup do
      @user = create(:user)
      @other_user = create(:user)

      as(@user) do
        @forum_post = create(:forum_post, body: "blah", creator: @user)
        @bulk_update_request = create(:bulk_update_request, forum_post: @forum_post)
      end
    end

    context "index action" do
      setup do
        @vote = create(:forum_post_vote, forum_post: @forum_post, creator: build(:user), score: 1)
        @negative_vote = create(:forum_post_vote, forum_post: @forum_post, score: -1)
        @unrelated_vote = as(@user) { create(:forum_post_vote, score: 0) }
      end

      should "list the votes" do
        get forum_post_votes_path

        assert_response :success
        assert_select "tbody tr", count: 3
        assert_select "#forum-post-vote-#{@vote.id} a", text: @vote.creator.pretty_name
      end

      should "show the score of upvotes and downvotes with a sign" do
        get forum_post_votes_path

        assert_response :success
        assert_select "#forum-post-vote-#{@vote.id} a[href='#{forum_post_votes_path(search: { score: 1 })}']", text: "+1"
        assert_select "#forum-post-vote-#{@negative_vote.id} a[href='#{forum_post_votes_path(search: { score: -1 })}']", text: "-1"
      end

      should respond_to_search.with { [@unrelated_vote, @negative_vote, @vote] }
      should respond_to_search(score: -1).with { @negative_vote }

      should respond_to_search(creator_name: -> { @vote.creator.name }).with { @vote }
      should respond_to_search(forum_post: { creator_name: -> { @user.name }}).with { [@negative_vote, @vote] }
      should respond_to_search(forum_post: { body_matches: "blah" }).with { [@negative_vote, @vote] }

      should "return 422 for a forum_post search param that isn't a hash" do
        get forum_post_votes_path, params: { search: { forum_post: "abc" }}, as: :json
        assert_response 422
        assert_equal("forum_post must be a hash", response.parsed_body["message"])

        get forum_post_votes_path, params: { search: { forum_post: ["1", "2"] }}, as: :json
        assert_response 422
      end

      should "not show votes on forum posts the user can't see" do
        hidden_vote = create(:forum_post_vote, forum_post: create(:forum_post, topic: create(:mod_up_forum_topic)))

        get_auth forum_post_votes_path, @user, as: :json
        assert_response :success
        assert_not_includes(response.parsed_body.pluck("id"), hidden_vote.id)

        get_auth forum_post_votes_path, create(:moderator_user), as: :json
        assert_response :success
        assert_includes(response.parsed_body.pluck("id"), hidden_vote.id)
      end
    end

    context "show action" do
      should "show the vote to all users" do
        @forum_post_vote = create(:forum_post_vote, forum_post: @forum_post)
        get forum_post_vote_path(@forum_post_vote), as: :json

        assert_response :success
        assert_equal(@forum_post_vote.id, response.parsed_body["id"])
        assert_equal(@forum_post_vote.creator_id, response.parsed_body["creator_id"])
      end

      should "not show votes on forum posts the user can't see" do
        hidden_vote = create(:forum_post_vote, forum_post: create(:forum_post, topic: create(:mod_up_forum_topic)))

        get_auth forum_post_vote_path(hidden_vote), @user, as: :json
        assert_response 404
      end
    end

    context "create action" do
      should "return 400 for a forum_post_id param that isn't a string or integer" do
        post_auth forum_post_votes_path, @user, params: { forum_post_id: [@forum_post.id], forum_post_vote: { score: 1 }}, as: :json
        assert_response 400
        assert_equal(0, @forum_post.votes.count)
      end

      should "work for a JSON response" do
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}, as: :json

        assert_response 201
        assert_equal(1, @forum_post.votes.count)
      end

      should "not allow scores that aren't 1, 0, or -1" do
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 2 }}, as: :json
        assert_response 422
        assert_equal(["must be 1, 0, or -1"], response.parsed_body.dig("errors", "score"))

        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: "abc" }}, as: :json
        assert_response 422
        assert_equal(["must be 1, 0, or -1"], response.parsed_body.dig("errors", "score"))

        assert_equal(0, @forum_post.votes.count)
      end

      should "not allow a score with extra characters after the number" do
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: "1abc" }}, as: :json

        assert_response 422
        assert_equal(0, @forum_post.votes.count)
      end

      should "allow members to vote" do
        assert_difference("ForumPostVote.count", 1) do
          post_auth forum_post_votes_path(format: :js), @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}
          assert_response :success
        end
      end

      should "escape HTML in the error message" do
        ForumPostVote.any_instance.stubs(:invalid?).returns(true)
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["<b>bad</b>"])
        post_auth forum_post_votes_path(format: :js), @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}

        assert_response :success
        assert_no_match(/<b>|\\u003cb/, response.body)
      end

      should "not allow privileged users to vote on private forum posts" do
        as(@user) { @forum_post.topic.update!(min_level: User::Levels::ADMIN) }
        assert_difference("ForumPostVote.count", 0) do
          post_auth forum_post_votes_path(format: :js), @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}
          assert_response 403
        end
      end

      should "allow creators to vote on their own BURs" do
        assert_difference("ForumPostVote.count", 1) do
          post_auth forum_post_votes_path(format: :js), @bulk_update_request.user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}
          assert_response :success
        end
      end

      should "rate limit votes by experience" do
        post_auth forum_post_votes_path(format: :js), @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}
        assert_rate_limit("forum_post_votes:write", per_minute: 1, burst: 10)

        travel(25.hours)
        post_auth forum_post_votes_path(format: :js), @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: -1 }}
        assert_rate_limit("forum_post_votes:write", per_minute: 4, burst: 20)
      end

      should "keep the first vote and show an error when a user votes twice" do
        user = create(:user)
        forum_post = as(create(:user)) { create(:forum_post) }
        create(:bulk_update_request, forum_post: forum_post)

        post_auth forum_post_votes_path(format: :js), user, params: { forum_post_id: forum_post.id, forum_post_vote: { score: 1 }}
        assert_response :success
        assert_equal([1], forum_post.votes.pluck(:score))

        post_auth forum_post_votes_path(format: :js), user, params: { forum_post_id: forum_post.id, forum_post_vote: { score: -1 }}
        assert_js_notice(:error, "Your vote has already been taken")
        assert_equal([1], forum_post.votes.pluck(:score))
      end
    end

    context "destroy action" do
      setup do
        @forum_post_vote = create(:forum_post_vote, creator: @user, forum_post: @forum_post)
      end

      should "allow members to destroy their own votes" do
        assert_difference("ForumPostVote.count", -1) do
          delete_auth forum_post_vote_path(@forum_post_vote.id, format: :js), @user
          assert_response :success
        end
      end

      should "not allow members to destroy other people's votes" do
        assert_difference("ForumPostVote.count", 0) do
          delete_auth forum_post_vote_path(@forum_post_vote.id, format: :js), @other_user
          assert_response 403
        end
      end

      should "not allow members to destroy their votes on approved BURs" do
        as(@user) { @bulk_update_request.update!(status: :approved) }
        assert_difference("ForumPostVote.count", 0) do
          delete_auth forum_post_vote_path(@forum_post_vote.id, format: :js), @user
          assert_response 403
        end
      end
    end
  end
end
