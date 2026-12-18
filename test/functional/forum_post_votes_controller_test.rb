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

      should "render" do
        get forum_post_votes_path
        assert_response :success
      end

      should respond_to_search.with { [@unrelated_vote, @negative_vote, @vote] }
      should respond_to_search(score: -1).with { @negative_vote }

      should respond_to_search(creator_name: -> { @vote.creator.name }).with { @vote }
      should respond_to_search(forum_post: { creator_name: -> { @user.name }}).with { [@negative_vote, @vote] }
      should respond_to_search(forum_post: { body_matches: "blah" }).with { [@negative_vote, @vote] }

      should "return 422 for a forum_post search param that isn't a hash" do
        get forum_post_votes_path, params: { search: { forum_post: "abc" }}, as: :json
        assert_response 422
        assert_equal("forum_post has an invalid value", response.parsed_body["message"])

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

        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: "1abc" }}, as: :json
        assert_response 422
        assert_equal(["must be 1, 0, or -1"], response.parsed_body.dig("errors", "score"))

        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: "1.9" }}, as: :json
        assert_response 422
        assert_equal(["must be 1, 0, or -1"], response.parsed_body.dig("errors", "score"))

        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: true }}, as: :json
        assert_response 422
        assert_equal(["must be 1, 0, or -1"], response.parsed_body.dig("errors", "score"))

        assert_equal(0, @forum_post.votes.count)
      end

      should "allow members to vote" do
        assert_difference("ForumPostVote.count", 1) do
          post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}, as: :turbo_stream
          assert_response :success
        end
      end

      should "show the validation error in the notice when the vote is invalid" do
        create(:forum_post_vote, forum_post: @forum_post, creator: @user, score: 1)
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: -1 }}, as: :turbo_stream

        assert_response 422
        assert_equal "text/vnd.turbo-stream.html", response.media_type
        assert_select "turbo-stream[action=replace][target=notice] template #notice[data-type=error] .prose", text: "Your vote has already been taken"
        assert_select "turbo-stream", count: 1
        assert_equal(1, @forum_post.votes.count)
      end

      should "escape HTML in the error message" do
        ActiveModel::Errors.any_instance.stubs(:full_messages).returns(["<script>alert(1)</script>"])
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 2 }}, as: :turbo_stream

        assert_response 422
        assert_no_match(/<script>/, response.body)
        assert_select "turbo-stream[target=notice] template #notice .prose", text: "<script>alert(1)</script>"
      end

      should "replace the list of votes and show a notice" do
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}, as: :turbo_stream

        assert_response :success
        assert_equal "text/vnd.turbo-stream.html", response.media_type
        assert_select "turbo-stream[action=replace][target=notice] template #notice[data-type=info][data-autoclose=true] .prose", text: "Voted"
        assert_select "turbo-stream[action=replace][target=forum-post-votes-for-#{@forum_post.id}] template .vote-score-up", text: @user.name
      end

      should "show an error notice when the user can't vote" do
        as(@user) { @forum_post.topic.update!(min_level: User::Levels::ADMIN) }
        post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}, as: :turbo_stream

        assert_response 403
        assert_equal "text/vnd.turbo-stream.html", response.media_type
        assert_select "turbo-stream[action=replace][target=notice] template #notice[data-type=error] .prose", text: "Access denied"
      end

      should "not allow privileged users to vote on private forum posts" do
        as(@user) { @forum_post.topic.update!(min_level: User::Levels::ADMIN) }
        assert_difference("ForumPostVote.count", 0) do
          post_auth forum_post_votes_path, @user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}, as: :turbo_stream
          assert_response 403
        end
      end

      should "allow creators to vote on their own BURs" do
        assert_difference("ForumPostVote.count", 1) do
          post_auth forum_post_votes_path, @bulk_update_request.user, params: { forum_post_id: @forum_post.id, forum_post_vote: { score: 1 }}, as: :turbo_stream
          assert_response :success
        end
      end
    end

    context "destroy action" do
      setup do
        @forum_post_vote = create(:forum_post_vote, creator: @user, forum_post: @forum_post)
      end

      should "allow members to destroy their own votes" do
        assert_difference("ForumPostVote.count", -1) do
          delete_auth forum_post_vote_path(@forum_post_vote.id), @user, as: :turbo_stream
          assert_response :success
        end

        assert_select "turbo-stream[action=replace][target=notice] template #notice .prose", text: "Unvoted"
        assert_select "turbo-stream[action=replace][target=forum-post-votes-for-#{@forum_post.id}] template [title='Vote up']"
      end

      should "not allow members to destroy other people's votes" do
        assert_difference("ForumPostVote.count", 0) do
          delete_auth forum_post_vote_path(@forum_post_vote.id), @other_user, as: :turbo_stream
          assert_response 403
        end
      end

      should "not allow members to destroy their votes on approved BURs" do
        as(@user) { @bulk_update_request.update!(status: :approved) }
        assert_difference("ForumPostVote.count", 0) do
          delete_auth forum_post_vote_path(@forum_post_vote.id), @user, as: :turbo_stream
          assert_response 403
        end
      end
    end
  end
end
