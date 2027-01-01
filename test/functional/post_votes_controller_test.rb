require "test_helper"

class PostVotesControllerTest < ActionDispatch::IntegrationTest
  context "The post vote controller" do
    setup do
      @user = create(:gold_user)
      @post = create(:post, tag_string: "dragon")
    end

    context "index action" do
      setup do
        @user = create(:user, enable_private_favorites: true)
        @upvote = create(:post_vote, user: @user, score: 1)
        @downvote = create(:post_vote, user: @user, score: -1)
      end

      should "render" do
        get post_votes_path

        assert_response :success
        assert_select "h1", text: "Post Votes"
      end

      should "render for a compact view" do
        get post_votes_path(variant: "compact")

        assert_response :success
        assert_select "h1", count: 0
        assert_select "input[name='search[user_name]']"
      end

      should "show public upvotes to anonymous users" do
        vote = create(:post_vote, score: 1)
        get post_votes_path

        assert_response :success
        assert_select "tbody tr", count: 1
        assert_select "td.voter-column a[href='#{user_path(vote.user)}']", text: vote.user.name
      end

      should "show the voters of private and removed votes to admins in the compact view" do
        @downvote.update!(is_deleted: true)
        get_auth post_votes_path(variant: "compact"), create(:admin_user)

        assert_response :success
        assert_select "td.voter-column a[href='#{user_path(@user)}']", text: @user.name, count: 2
        assert_select "td.score-column", text: /-1\s+\(deleted\)/
        assert_select "a[data-method=delete]", text: "Remove", count: 1
      end

      should "render for a tooltip" do
        get post_votes_path(search: { post_id: @upvote.post_id }, variant: "tooltip")
        assert_response :success
        assert_select "#page", count: 0
        assert_select "#page-footer", count: 0
      end

      should "render for a tooltip when the browser adds image types to the Accept header" do
        get post_votes_path(search: { post_id: @upvote.post_id }, variant: "tooltip"), headers: { Accept: "*/*,image/webp" }, xhr: true

        assert_response :success
        assert_select ".post-votes-tooltip"
      end

      should "return JSON when the Accept header prefers JSON" do
        get post_votes_path, headers: { Accept: "application/json, */*" }, xhr: true

        assert_response :success
        assert_equal("application/json", response.media_type)
      end

      should "render for a tooltip in any format that shows HTML" do
        get post_votes_path(search: { post_id: @upvote.post_id }, variant: "tooltip", format: :js), xhr: true
        assert_response :success
        assert_select ".post-votes-tooltip"

        get post_votes_path(search: { post_id: @upvote.post_id }, variant: "tooltip"), headers: { Accept: "application/pdf,*/*" }, xhr: true
        assert_response :success
        assert_select ".post-votes-tooltip"
      end

      should "return a 404 for a tooltip without a post" do
        get post_votes_path(variant: "tooltip")
        assert_response 404

        get post_votes_path(search: { post_id: 0 }, variant: "tooltip")
        assert_response 404
      end

      context "as a user" do
        should "show the user all their own votes" do
          get_auth post_votes_path, @user
          assert_response :success
          assert_select "tbody tr", 2

          get_auth post_votes_path(search: { user_id: @user.id }), @user
          assert_response :success
          assert_select "tbody tr", 2

          get_auth post_votes_path(search: { user_name: @user.name }), @user
          assert_response :success
          assert_select "tbody tr", 2
        end

        should "not show the user their removed votes" do
          @downvote.update!(is_deleted: true)

          get_auth post_votes_path, @user, as: :json
          assert_response :success
          assert_equal([@upvote.id], response.parsed_body.pluck("id"))
        end

        should "not show private upvotes to other users" do
          get_auth post_votes_path, create(:user)
          assert_response :success
          assert_select "tbody tr", 0

          get_auth post_votes_path(search: { user_id: @user.id }), create(:user)
          assert_response :success
          assert_select "tbody tr", 0

          get_auth post_votes_path(search: { user_name: @user.name }), create(:user)
          assert_response :success
          assert_select "tbody tr", 0
        end

        should "not show downvotes to other users" do
          @user.update!(enable_private_favorites: false)

          get_auth post_votes_path, create(:user)
          assert_response :success
          assert_select "tbody tr[data-score=1]", 1
          assert_select "tbody tr[data-score=-1]", 0

          get_auth post_votes_path(search: { user_id: @user.id }), create(:user)
          assert_response :success
          assert_select "tbody tr[data-score=1]", 1
          assert_select "tbody tr[data-score=-1]", 0

          get_auth post_votes_path(search: { user_name: @user.name }), create(:user)
          assert_response :success
          assert_select "tbody tr[data-score=1]", 1
          assert_select "tbody tr[data-score=-1]", 0
        end
      end

      context "as an admin" do
        should "show all votes by other users" do
          @admin = create(:admin_user)

          get_auth post_votes_path, @admin
          assert_response :success
          assert_select "tbody tr", 2

          get_auth post_votes_path(search: { user_id: @user.id }), @admin
          assert_response :success
          assert_select "tbody tr", 2

          get_auth post_votes_path(search: { user_name: @user.name }), @admin
          assert_response :success
          assert_select "tbody tr", 2

          get_auth post_votes_path(search: { user: { level: @user.level }}), @admin
          assert_response :success
          assert_select "tbody tr", 2
        end
      end

      should "let banned users remove their own votes from the list of votes" do
        banned_user = create(:banned_user)
        vote = create(:post_vote, post: @post, user: banned_user, score: 1)
        other_vote = create(:post_vote, post: @post, score: 1)

        get_auth post_votes_path, banned_user
        assert_response :success
        assert_select "a[data-method=delete][href='#{post_vote_path(vote, variant: "listing")}']", text: "Remove"
        assert_select "a[data-method=delete][href='#{post_vote_path(other_vote, variant: "listing")}']", count: 0

        delete_auth post_vote_path(vote, variant: "listing"), banned_user, xhr: true
        assert_response :success
        assert_equal(true, vote.reload.is_deleted?)
        assert_equal(1, @post.reload.score)
      end
    end

    context "show action" do
      context "for a deleted vote" do
        setup do
          @user = create(:user)
          @post_vote = create(:post_vote, user: @user, score: 1, is_deleted: true)
        end

        should "not show the vote to the voter" do
          get_auth post_vote_path(@post_vote), @user, as: :json
          assert_response 403
        end

        should "show the vote to admins" do
          get_auth post_vote_path(@post_vote), create(:admin_user), as: :json

          assert_response :success
          assert_equal(@post_vote.id, response.parsed_body["id"])
          assert_equal(@user.id, response.parsed_body["user_id"])
        end
      end

      context "for a public upvote" do
        setup do
          @user = create(:user, enable_private_favorites: false)
          @post_vote = create(:post_vote, user: @user, score: 1)
        end

        should "show the voter to everyone" do
          get post_vote_path(@post_vote), as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["user_id"])
        end
      end

      context "for a private upvote" do
        setup do
          @user = create(:user, enable_private_favorites: true)
          @post_vote = create(:post_vote, user: @user, score: 1)
        end

        should "show the voter to themselves" do
          get_auth post_vote_path(@post_vote), @user, as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["user_id"])
        end

        should "show the voter to admins" do
          get_auth post_vote_path(@post_vote), create(:admin_user), as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["user_id"])
        end

        should "not show the voter to other users" do
          get post_vote_path(@post_vote), as: :json

          assert_response 403
          assert_nil(response.parsed_body["user_id"])
        end
      end

      context "for a downvote" do
        setup do
          @user = create(:user, enable_private_favorites: false)
          @post_vote = create(:post_vote, user: @user, score: -1)
        end

        should "show the voter to themselves" do
          get_auth post_vote_path(@post_vote), @user, as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["user_id"])
        end

        should "show the voter to admins" do
          get_auth post_vote_path(@post_vote), create(:admin_user), as: :json

          assert_response :success
          assert_equal(@user.id, response.parsed_body["user_id"])
        end

        should "not show the voter to other users" do
          get post_vote_path(@post_vote), as: :json

          assert_response 403
          assert_nil(response.parsed_body["user_id"])
        end
      end
    end

    context "create action" do
      should "work for a JSON response" do
        post_auth post_post_votes_path(post_id: @post.id, score: 1), @user, as: :json

        assert_response 201
        assert_equal(1, @post.reload.score)
      end

      should "return 404 for a nonexistent post" do
        post_auth post_post_votes_path(post_id: 0, score: 1), @user, as: :json
        assert_response 404
      end

      should "return 400 for a score param that's missing or isn't a string or integer" do
        post_auth post_post_votes_path(post_id: @post.id, score: ["1"]), @user, as: :json
        assert_response 400

        post_auth post_post_votes_path(post_id: @post.id, score: { a: 1 }), @user, as: :json
        assert_response 400

        post_auth post_post_votes_path(post_id: @post.id), @user, as: :json
        assert_response 400
        assert_equal(0, @post.reload.score)
      end

      should "return an error for an invalid score" do
        vote = create(:post_vote, post: @post, user: @user, score: -1)

        post_auth post_post_votes_path(post_id: @post.id, score: 5), @user, as: :json
        assert_response 422
        assert_equal(["must be 1 or -1"], response.parsed_body.dig("errors", "score"))

        post_auth post_post_votes_path(post_id: @post.id, score: "abc"), @user, as: :json
        assert_response 422
        assert_equal(["must be 1 or -1"], response.parsed_body.dig("errors", "score"))

        assert_equal(false, vote.reload.is_deleted?)
        assert_equal(-1, @post.reload.score)
      end

      should "not count a malformed score as a post vote" do
        post = create(:post)
        post_auth post_post_votes_path(post_id: post.id), create(:gold_user), params: { score: "1abc" }, as: :json

        assert_response 422
        assert_equal(0, post.reload.score)
      end

      should "not vote on a post when the score is missing or blank" do
        post = create(:post)

        assert_no_difference("PostVote.count") do
          post_auth post_post_votes_path(post, format: :json), @user, params: {}, as: :json
          assert_response 400

          post_auth post_post_votes_path(post, format: :json), @user, params: { score: nil }, as: :json
          assert_response 400

          post_auth post_post_votes_path(post, format: :json), @user, params: { score: "" }, as: :json
          assert_response 400
        end
      end

      should "not allow anonymous users to vote" do
        post post_post_votes_path(post_id: @post.id, score: 1), xhr: true

        assert_response 403
        assert_equal(0, @post.reload.score)
      end

      should "not allow banned users to vote" do
        post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:banned_user), xhr: true

        assert_response 403
        assert_equal(0, @post.reload.score)
      end

      should "not allow restricted users to vote" do
        post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:restricted_user), xhr: true

        assert_response 403
        assert_equal(0, @post.reload.score)
      end

      should "allow members to vote" do
        post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:user), xhr: true

        assert_response :success
        assert_equal(1, @post.reload.score)
      end

      should "not allow members to vote on a banned post" do
        @post.update!(is_banned: true)
        post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:user), as: :json

        assert_response 403
        assert_equal(0, @post.reload.score)
      end

      should "allow approvers to vote on a banned post" do
        @post.update!(is_banned: true)
        post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:approver), as: :json

        assert_response 201
        assert_equal(1, @post.reload.score)
      end

      should "not allow members to vote on a level-restricted post" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          @post.update!(tag_string: "restricted_tag")
          post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:user), as: :json

          assert_response 403
          assert_equal(0, @post.reload.score)
        end
      end

      should "allow gold users to vote on a level-restricted post" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          @post.update!(tag_string: "restricted_tag")
          post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:gold_user), as: :json

          assert_response 201
          assert_equal(1, @post.reload.score)
        end
      end

      should "not allow voting on a post hidden by safe mode" do
        @post.update!(rating: "e")
        CurrentUser.stubs(:safe_mode?).returns(true)
        post_auth post_post_votes_path(post_id: @post.id, score: 1), create(:user), as: :json

        assert_response 403
        assert_equal(0, @post.reload.score)
      end

      should "not allow invalid scores" do
        post_auth post_post_votes_path(post_id: @post.id, score: 3), @user, xhr: true

        assert_response :success
        assert_equal(0, @post.reload.score)
        assert_equal(0, @post.up_score)
        assert_equal(0, @post.votes.count)
      end

      should "increment a post's score if the score is positive" do
        post_auth post_post_votes_path(post_id: @post.id, score: 1), @user, xhr: true

        assert_response :success
        assert_equal(1, @post.reload.score)
        assert_equal(1, @post.up_score)
        assert_equal(1, @post.votes.count)
      end

      should "decrement a post's score if the score is negative" do
        post_auth post_post_votes_path(post_id: @post.id, score: -1), @user, xhr: true

        assert_response :success
        assert_equal(-1, @post.reload.score)
        assert_equal(-1, @post.down_score)
        assert_equal(1, @post.votes.count)
      end

      context "for a post that has already been voted on" do
        should "replace the vote" do
          vote = create(:post_vote, post: @post, user: @user, score: 1)
          post_auth post_post_votes_path(post_id: @post.id, score: -1), @user, xhr: true

          assert_response :success
          assert_equal(-1, @post.reload.score)
          assert_equal(0, @post.up_score)
          assert_equal(-1, @post.down_score)
          assert_equal(1, @post.votes.negative.active.count)
          assert_equal(1, @post.votes.positive.deleted.count)
          assert_equal(true, vote.reload.is_deleted?)
        end

        should "count voting the same way twice as one vote" do
          user = create(:user)
          post = create(:post)

          post_auth post_post_votes_path(post_id: post.id, score: 1), user, as: :json
          post_auth post_post_votes_path(post_id: post.id, score: 1), user, as: :json

          assert_response 201
          assert_equal(1, post.reload.score)
          assert_equal(1, post.up_score)
          assert_equal(1, post.votes.active.count)
          assert_equal(1, post.votes.deleted.count)
        end

        should "count a new vote once after an admin removed the user's first vote" do
          old_vote = create(:post_vote, post: @post, user: @user, score: 1)
          delete_auth post_vote_path(old_vote), create(:admin_user), as: :json
          assert_equal(true, old_vote.reload.is_deleted?)
          assert_equal(0, @post.reload.score)

          post_auth post_post_votes_path(post_id: @post.id, score: 1), @user, as: :json
          assert_response 201
          assert_equal([old_vote.id], @post.votes.deleted.ids)
          assert_equal(1, @post.votes.active.count)
          assert_equal(1, @post.reload.score)
          assert_equal(1, @post.up_score)
        end
      end

      should "rate limit upvotes and downvotes by experience" do
        post_auth post_post_votes_path(post_id: @post.id, score: 1), @user, xhr: true
        assert_rate_limit("post_votes:write", per_minute: 8, burst: 10)

        post_auth post_post_votes_path(post_id: @post.id, score: -1), @user, xhr: true
        assert_rate_limit("post_votes:write", per_minute: 1, burst: 5)

        travel(25.hours)
        post_auth post_post_votes_path(post_id: @post.id, score: 1), @user, xhr: true
        assert_rate_limit("post_votes:write", per_minute: 60, burst: 20)

        post_auth post_post_votes_path(post_id: @post.id, score: -1), @user, xhr: true
        assert_rate_limit("post_votes:write", per_minute: 30, burst: 20)
      end
    end

    context "destroy action" do
      setup do
        @vote = create(:post_vote, post: @post, user: @user, score: 1)
      end

      should "allow users to remove their own votes" do
        delete_auth post_vote_path(@vote), @user, xhr: true

        assert_response :success
        assert_equal(0, @post.reload.score)
        assert_equal(0, @post.up_score)
        assert_equal(0, @post.votes.active.count)
        assert_equal(true, @vote.reload.is_deleted?)
      end

      should "not leave a mod action when admins remove their own votes" do
        vote = create(:post_vote, post: @post, user: create(:admin_user))
        delete_auth post_vote_path(vote), vote.user, xhr: true

        assert_response :success
        assert_equal(true, vote.reload.is_deleted?)
        assert_equal(0, ModAction.post_vote_delete.count)
      end

      should "not allow regular users to remove votes by other users" do
        delete_auth post_vote_path(@vote), create(:user), xhr: true

        assert_response 403
        assert_equal(1, @post.reload.score)
        assert_equal(1, @post.up_score)
        assert_equal(1, @post.votes.active.count)
        assert_equal(false, @vote.reload.is_deleted?)
      end

      should "allow admins to remove votes by other users" do
        admin = create(:admin_user)
        delete_auth post_vote_path(@vote), admin, xhr: true

        assert_response :success
        assert_equal(0, @post.reload.score)
        assert_equal(0, @post.up_score)
        assert_equal(0, @post.votes.active.count)
        assert_equal(true, @vote.reload.is_deleted?)
        assert_match(/deleted post vote #\d+ on post #\d+/, ModAction.post_vote_delete.last.description)
        assert_equal(@vote, ModAction.last.subject)
        assert_equal(admin, ModAction.last.creator)
      end

      should "not fail when attempting to remove an already removed vote" do
        @vote.soft_delete!
        delete_auth post_vote_path(@vote), @user, xhr: true

        assert_response :success
        assert_equal(0, @post.reload.score)
        assert_equal(0, @post.up_score)
        assert_equal(0, @post.votes.active.count)
        assert_equal(true, @vote.reload.is_deleted?)
      end

      should "keep the user's new vote when they remove their old vote again" do
        post = create(:post)
        old_vote = create(:post_vote, post: post, user: @user, score: 1)
        delete_auth post_vote_path(old_vote), @user, as: :json
        assert_equal(0, post.reload.score)

        post_auth post_post_votes_path(post_id: post.id, score: 1), @user, as: :json
        assert_response 201
        new_vote = post.votes.active.sole

        delete_auth post_vote_path(old_vote), @user, as: :json
        assert_response :success
        assert_equal([new_vote.id], post.votes.active.ids)
        assert_equal(1, post.reload.score)
        assert_equal(1, post.up_score)
      end

      should "return 400 for an id param that is an array or hash" do
        delete_auth post_post_votes_path(@post, id: [@vote.id]), @user
        assert_response 400

        delete_auth post_post_votes_path(@post, id: { a: @vote.id }), @user
        assert_response 400
      end

      should "only subtract the vote from the score once when it's removed twice at the same time" do
        admin = create(:admin_user)
        post = create(:post)
        vote = create(:post_vote, post: post, user: @user, score: 1)
        stale_vote = PostVote.find(vote.id)
        stale_vote.post
        assert_equal([1, 1], [post.reload.score, post.up_score])

        delete_auth post_vote_path(vote), admin, xhr: true
        assert_response :success
        assert_equal([0, 0], [post.reload.score, post.up_score])

        PostVote.stubs(:find).with(vote.id.to_s).returns(stale_vote)
        delete_auth post_vote_path(vote), admin, xhr: true
        assert_response :success
        assert_equal([0, 0], [post.reload.score, post.up_score])
        assert_equal(1, ModAction.post_vote_delete.count)
      end
    end
  end
end
