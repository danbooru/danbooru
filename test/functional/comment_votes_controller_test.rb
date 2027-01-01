require "test_helper"

class CommentVotesControllerTest < ActionDispatch::IntegrationTest
  context "A comment votes controller" do
    setup do
      @user = create(:user)
      @comment = create(:comment, creator: @user)
    end

    context "index action" do
      setup do
        @voter = create(:gold_user)
        @vote = as(@voter) { create(:comment_vote, comment: @comment, user: @voter) }
        @negative_vote = create(:comment_vote, comment: @comment, score: -1)
        @unrelated_vote = create(:comment_vote)
      end

      context "as a user" do
        should "not show other users' votes" do
          get_auth comment_votes_path, @user

          assert_response :success
          assert_select "h1", text: "Comment Votes"
          assert_select "tbody tr", count: 0
        end

        should "not show the text or creator of a deleted comment the user voted on" do
          @comment.update!(body: "secret", is_deleted: true)
          get_auth comment_votes_path, @voter

          assert_response :success
          assert_select "tbody tr", count: 1
          assert_select "td.comment-column", text: "[deleted]"
          assert_select "td.commenter-column", text: /\[deleted\]/
          assert_select "td.commenter-column a[href='#{user_path(@user)}']", count: 0
        end

        should "render for a tooltip" do
          get_auth comment_votes_path(comment_id: @comment.id, variant: "tooltip"), @user
          assert_response :success
          assert_select "#page", count: 0
          assert_select "#page-footer", count: 0
        end

        should respond_to_search.with { [] }
      end

      context "as a moderator" do
        should "show who voted on each comment" do
          get_auth comment_votes_path, create(:moderator_user)

          assert_response :success
          assert_select "td.voter-column a[href='#{user_path(@voter)}']", text: @voter.name
          assert_select "td.voter-column a[href='#{user_path(@negative_vote.user)}']", text: @negative_vote.user.name
          assert_select "td.commenter-column a[href='#{user_path(@user)}']", text: @user.name
        end

        should "render for a tooltip" do
          get_auth comment_votes_path(comment_id: @comment.id, variant: "tooltip"), create(:mod_user)
          assert_response :success
          assert_select "#page", count: 0
          assert_select "#page-footer", count: 0
        end

        context "respond to search" do
          comment_votes = respond_to_search.as_user { create(:moderator_user) }
          should comment_votes.with { [@unrelated_vote, @negative_vote, @vote] }
          should comment_votes.search_params(score: -1).with { @negative_vote }

          should comment_votes.search_params(comment: { creator_name: -> { @user.name }}).with { [@negative_vote, @vote] }
          should comment_votes.search_params(user_name: -> { @voter.name }).with { @vote }
          should comment_votes.search_params(user: { level: User::Levels::GOLD }).with { @vote }
        end
      end

      context "compact variant" do
        should "list the votes and voters" do
          get_auth comment_votes_path(variant: "compact"), create(:moderator_user)

          assert_response :success
          assert_select "tbody tr", count: 3
          assert_select "#comment-vote-#{@vote.id} a", text: @voter.pretty_name
        end
      end

      should "render for a tooltip when the browser adds image types to the Accept header" do
        get comment_votes_path(comment_id: @comment.id, variant: "tooltip"), headers: { Accept: "*/*,image/webp" }, xhr: true

        assert_response :success
        assert_select ".comment-votes-tooltip"
      end

      should "render for a tooltip in any format that shows HTML" do
        get comment_votes_path(comment_id: @comment.id, variant: "tooltip", format: :js), xhr: true
        assert_response :success
        assert_select ".comment-votes-tooltip"

        get comment_votes_path(comment_id: @comment.id, variant: "tooltip"), headers: { Accept: "application/pdf,*/*" }, xhr: true
        assert_response :success
        assert_select ".comment-votes-tooltip"
      end

      should "return a 404 for a tooltip without a comment" do
        get comment_votes_path(variant: "tooltip")
        assert_response 404
      end

      should "only show the tooltip for a deleted comment to moderators" do
        @comment.update!(is_deleted: true)

        get comment_votes_path(comment_id: @comment.id, variant: "tooltip")
        assert_response 403

        get_auth comment_votes_path(comment_id: @comment.id, variant: "tooltip"), create(:user)
        assert_response 403

        get_auth comment_votes_path(search: { comment_id: @comment.id }, variant: "tooltip"), @comment.creator
        assert_response 403

        get_auth comment_votes_path(comment_id: @comment.id, variant: "tooltip"), create(:moderator_user)
        assert_response :success
        assert_select ".comment-votes-tooltip"
      end

      should "return 400 for a comment_id param that is an array or hash" do
        get comment_votes_path(comment_id: [@comment.id], variant: "tooltip")
        assert_response 400

        get comment_votes_path(comment_id: { a: @comment.id }, variant: "tooltip")
        assert_response 400
      end
    end

    context "show action" do
      setup do
        @comment_vote = create(:comment_vote, comment: @comment, user: @user)
      end

      should "show the vote to the voter" do
        get_auth comment_vote_path(@comment_vote), @user, as: :json

        assert_response :success
        assert_equal(@comment_vote.id, response.parsed_body["id"])
      end

      should "show the vote to moderators" do
        get_auth comment_vote_path(@comment_vote), create(:moderator_user), as: :json

        assert_response :success
        assert_equal(@comment_vote.id, response.parsed_body["id"])
      end

      should "not show the vote to other users" do
        get_auth comment_vote_path(@comment_vote), create(:user), as: :json
        assert_response 403
      end
    end

    context "create action" do
      setup do
        @user = create(:user)
        @comment = create(:comment)
      end

      should "work for a JSON response" do
        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, params: { score: 1, format: "json" }

        assert_response 201
        assert_equal(1, @comment.reload.score)
      end

      should "work for a comment that contains a media embed" do
        @comment.update!(body: "!post ##{@comment.post.id}")

        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, params: { score: 1 }, xhr: true

        assert_response :success
        assert_equal(1, @comment.reload.score)
      end

      should "keep the non-AJAX reply link when voting from the comments index grouped by comment" do
        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, params: { score: 1, component: { context: "index_by_comment" }}, xhr: true

        assert_response :success
        assert_match(%r{<a href=\\"/comments/new\?}, response.body)
      end

      should "render the comment with the given component options when voting" do
        post_auth comment_comment_votes_path(@comment, format: :js), @user, params: { score: 1, component: { classes: "foo-class" }}, xhr: true

        assert_response :success
        assert_match(/foo-class/, response.body)
      end

      should "not allow anonymous users to vote" do
        post comment_comment_votes_path(comment_id: @comment.id, score: "1"), xhr: true
        assert_response 403
      end

      should "create a upvote" do
        assert_difference("CommentVote.count", 1) do
          post_auth comment_comment_votes_path(comment_id: @comment.id, score: "1"), @user, xhr: true
        end

        assert_response :success
        assert_equal(1, @comment.reload.score)
      end

      should "create a downvote" do
        assert_difference("CommentVote.count", 1) do
          post_auth comment_comment_votes_path(comment_id: @comment.id, score: "-1"), @user, xhr: true
        end

        assert_response :success
        assert_equal(-1, @comment.reload.score)
      end

      should "ignore duplicate votes" do
        vote = create(:comment_vote, comment: @comment, user: @user, score: 1)
        assert_equal(1, vote.comment.reload.score)

        assert_difference("CommentVote.count", 1) do
          post_auth comment_comment_votes_path(comment_id: @comment.id, score: "1"), @user, xhr: true
        end

        assert_response :success
        assert_equal(1, @comment.reload.score)
        assert_equal(1, @comment.votes.active.count)
        assert_equal(1, @comment.votes.deleted.count)
      end

      should "automatically undo existing votes" do
        create(:comment_vote, comment: @comment, user: @user, score: -1)
        assert_equal(-1, @comment.reload.score)

        assert_difference("CommentVote.count", 1) do
          post_auth comment_comment_votes_path(comment_id: @comment.id, score: "1"), @user, xhr: true
        end

        assert_response :success
        assert_equal(1, @comment.reload.score)
        assert_equal(1, @comment.votes.active.count)
        assert_equal(1, @comment.votes.deleted.count)
        assert_equal(0, ModAction.comment_vote_delete.count)
      end

      should "keep the existing vote when the new vote is invalid" do
        vote = create(:comment_vote, comment: @comment, user: @user, score: 1)

        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, params: { score: 5 }, as: :json
        assert_response 422
        assert_equal(["must be 1 or -1"], response.parsed_body.dig("errors", "score"))

        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, params: { score: "abc" }, as: :json
        assert_response 422
        assert_equal(["must be 1 or -1"], response.parsed_body.dig("errors", "score"))

        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, as: :json
        assert_response 400

        post_auth comment_comment_votes_path(comment_id: @comment.id), @user, params: { score: [-1] }, as: :json
        assert_response 400

        assert_equal(false, vote.reload.is_deleted?)
        assert_equal(1, @comment.reload.score)
        assert_equal(1, @comment.votes.count)
      end

      should "not count a malformed score as a comment vote" do
        comment = create(:comment)
        vote = create(:comment_vote, comment: comment, user: @user, score: -1)
        post_auth comment_comment_votes_path(comment_id: comment.id), @user, params: { score: "1abc" }, as: :json

        assert_response 422
        assert_equal(false, vote.reload.is_deleted?)
        assert_equal(-1, comment.reload.score)
      end

      should "not vote on a comment when the score is missing or blank" do
        comment = create(:comment)

        assert_no_difference("CommentVote.count") do
          post_auth comment_comment_votes_path(comment, format: :json), @user, params: {}, as: :json
          assert_response 400

          post_auth comment_comment_votes_path(comment, format: :json), @user, params: { score: nil }, as: :json
          assert_response 400

          post_auth comment_comment_votes_path(comment, format: :json), @user, params: { score: "" }, as: :json
          assert_response 400
        end
      end

      should "not allow members to vote on comments on banned posts" do
        @comment.post.update!(is_banned: true)
        post_auth comment_comment_votes_path(comment_id: @comment.id, score: -1), @user, as: :json

        assert_response 403
        assert_equal(0, @comment.reload.score)
      end

      should "allow approvers to vote on comments on banned posts" do
        @comment.post.update!(is_banned: true)
        post_auth comment_comment_votes_path(comment_id: @comment.id, score: 1), create(:approver), as: :json

        assert_response 201
        assert_equal(1, @comment.reload.score)
      end

      should "not allow voting on deleted comments" do
        @comment.update!(is_deleted: true)

        assert_difference("CommentVote.count", 0) do
          post_auth comment_comment_votes_path(comment_id: @comment.id, score: "1"), @user, xhr: true
        end

        assert_response 403
        assert_equal(0, @comment.reload.score)
      end

      should "not update the comment's updated_at or updater_id" do
        assert_no_difference(["@comment.updater_id", "@comment.reload.updated_at"]) do
          assert_difference("CommentVote.count", 1) do
            post_auth comment_comment_votes_path(comment_id: @comment.id, score: "1"), @user, xhr: true

            assert_response :success
            assert_equal(1, @comment.reload.score)
          end
        end
      end

      should "rate limit votes by experience" do
        post_auth comment_comment_votes_path(comment_id: @comment.id, score: 1), @user, xhr: true
        assert_rate_limit("comment_votes:write", per_minute: 1, burst: 30)

        travel(25.hours)
        post_auth comment_comment_votes_path(comment_id: @comment.id, score: -1), @user, xhr: true
        assert_rate_limit("comment_votes:write", per_minute: 8, burst: 60)
      end
    end

    context "#destroy" do
      should "allow users to remove their own comment votes" do
        @vote = create(:comment_vote, user: @user)
        assert_equal(1, @vote.comment.score)

        assert_difference("CommentVote.count", 0) do
          delete_auth comment_vote_path(@vote), @user, xhr: true

          assert_response :success
          assert_equal(true, @vote.reload.is_deleted?)
          assert_equal(0, @vote.comment.score)

          assert_equal(false, ModAction.comment_vote_delete.exists?)
        end
      end

      should "render the comment with the given component options when unvoting" do
        vote = create(:comment_vote, comment: @comment, user: @user)
        delete_auth comment_vote_path(vote, format: :js), @user, params: { component: { classes: "foo-class" }}, xhr: true

        assert_response :success
        assert_match(/foo-class/, response.body)
      end

      should "allow users to remove their vote from a deleted comment without showing the comment" do
        comment = create(:comment, body: "secret")
        vote = create(:comment_vote, comment: comment, user: @user, score: 1)
        assert_equal(1, comment.reload.score)
        comment.update!(is_deleted: true, updater: create(:moderator_user))

        delete_auth comment_vote_path(vote), @user, xhr: true

        assert_response :success
        assert_equal(true, vote.reload.is_deleted?)
        assert_equal(0, comment.reload.score)
        assert_no_match(/secret/, response.body)
      end

      should "not allow normal users to remove comment votes by other users" do
        @vote = create(:comment_vote)
        assert_equal(1, @vote.comment.score)

        assert_difference("CommentVote.count", 0) do
          delete_auth comment_vote_path(@vote), @user, xhr: true, params: { variant: "listing" }

          assert_response 403
          assert_equal(false, @vote.reload.is_deleted?)
          assert_equal(1, @vote.comment.score)
        end
      end

      should "not allow deleting already deleted votes" do
        @vote = create(:comment_vote, user: @user, is_deleted: true)
        delete_auth comment_vote_path(@vote), @user, xhr: true
        assert_response 403
      end

      should "not subtract the score twice when deleting the same vote concurrently" do
        vote = create(:comment_vote, comment: @comment, user: @user, score: 1)
        stale_vote = CommentVote.find(vote.id)

        delete_auth comment_vote_path(vote), @user, xhr: true
        assert_response :success
        assert_equal(0, @comment.reload.score)

        CommentVote.stubs(:find).with(vote.id.to_s).returns(stale_vote)
        delete_auth comment_vote_path(vote), @user, xhr: true
        assert_response :success
        assert_equal(0, @comment.reload.score)
      end

      should "allow admins to remove comment votes by other users" do
        @vote = create(:comment_vote)
        assert_equal(1, @vote.comment.score)

        assert_difference("CommentVote.count", 0) do
          admin = create(:admin_user)
          delete_auth comment_vote_path(@vote), admin, xhr: true, params: { variant: "listing" }

          assert_response :success
          assert_equal(true, @vote.reload.is_deleted?)
          assert_equal(0, @vote.comment.score)

          assert_equal("comment_vote_delete", ModAction.last.category)
          assert_match(/deleted comment vote/, ModAction.last.description)
          assert_equal(@vote, ModAction.last.subject)
          assert_equal(admin, ModAction.last.creator)
        end
      end

      context "deleting a vote on a comment that already has deleted votes" do
        setup do
          create(:comment_vote, comment: @comment, user: @user, score: 1, is_deleted: true)
          create(:comment_vote, comment: @comment, user: @user, score: -1, is_deleted: true)
        end

        should "delete the current active vote" do
          @vote = create(:comment_vote, comment: @comment, user: @user)
          delete_auth comment_vote_path(@vote), @user, xhr: true

          assert_response :success
          assert_equal(true, @vote.reload.is_deleted?)
        end
      end

      should "return 400 for an id param that is an array or hash" do
        vote = create(:comment_vote, comment: @comment, user: @user)

        delete_auth comment_comment_votes_path(@comment, id: [vote.id]), @user
        assert_response 400

        delete_auth comment_comment_votes_path(@comment, id: { a: vote.id }), @user
        assert_response 400
      end
    end
  end
end
