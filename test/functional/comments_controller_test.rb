require "test_helper"

class CommentsControllerTest < ActionDispatch::IntegrationTest
  context "A comments controller" do
    setup do
      @mod = create(:moderator_user)
      @user = create(:member_user)
      @post = create(:post)
    end

    should "redirect to the front page when comments are disabled" do
      Danbooru.config.stubs(:comments_enabled?).returns(false)

      get comments_path
      assert_redirected_to root_path

      get comments_path(format: :json)
      assert_response :success
    end

    context "index action" do
      should "return 400 for a post_id param that isn't a string or integer for .js" do
        get comments_path(post_id: [@post.id]), xhr: true
        assert_response 400
      end

      context "grouped by post" do
        should "not show more than 200 posts per page" do
          @post.update_columns(last_comment_bumped_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations
          md5s = Array.new(200) { SecureRandom.hex(16) }
          media_asset_ids = MediaAsset.insert_all!(md5s.map { |md5| @post.media_asset.attributes.except("id").merge("md5" => md5, "file_key" => MediaAsset.generate_file_key) }, returning: :id).pluck("id") # rubocop:disable Rails/SkipsModelValidations
          MediaMetadata.insert_all!(media_asset_ids.map { |id| { media_asset_id: id } }) # rubocop:disable Rails/SkipsModelValidations
          Post.insert_all!(md5s.map { |md5| @post.attributes.except("id").merge("md5" => md5) }) # rubocop:disable Rails/SkipsModelValidations

          get comments_path(group_by: "post", limit: 1000)
          assert_response :success
          assert_select "#p-index-by-post > div.post", count: 200
        end

        should "render all comments for .js" do
          @comment = create(:comment, post: @post)
          get comments_path(post_id: @post.id), xhr: true

          assert_response :success
          assert_equal("text/javascript", response.media_type)
        end

        should "show old comments that are over the line limit in full" do
          comment = create(:comment, post: @post)
          comment.update_columns(body: "[expand]#{"a\n\n" * 1000}[/expand]\n\n" * 2)
          get comments_path(group_by: "post")

          assert_response :success
          assert_select "#comment_#{comment.id} .body details", count: 2
          assert_select "#comment_#{comment.id} .body details p", count: 2000
        end

        should "show posts with visible comments" do
          @comment = create(:comment, post: @post)
          get comments_path(group_by: "post")

          assert_response :success
          assert_select "div#post_#{@post.id}", 1
          assert_select "div#post_#{@post.id} .comment", 1
          assert_select "div#post_#{@post.id} .show-all-comments-link", 0

          assert_select ".new-comment a", count: 1, text: "Leave a comment"
        end

        should "only show posts that match the tags param" do
          other_post = create(:post, tag_string: "touhou")
          create(:comment, post: @post)
          create(:comment, post: other_post)
          get comments_path(group_by: "post", tags: "touhou")

          assert_response :success
          assert_select "#p-index-by-post > div.post", count: 1
          assert_select "div#post_#{other_post.id}", count: 1
        end

        should "return 400 for a tags param that isn't a string" do
          get comments_path(group_by: "post", tags: ["touhou"])
          assert_response 400

          get comments_path(group_by: "post", tags: { a: "touhou" })
          assert_response 400
        end

        should "not bump posts with nonbumping comments" do
          create(:comment, post: @post, do_not_bump_post: true)
          get comments_path(group_by: "post")

          assert_response :success
          assert_select "#post_#{@post.id}", 0
        end

        should "not bump posts with only deleted comments" do
          create(:comment, post: @post, is_deleted: true)
          get comments_path(group_by: "post")

          assert_response :success
          assert_select "#post_#{@post.id}", 0
        end
      end

      context "grouped by comment" do
        should "list the comments" do
          create(:comment)

          get comments_path(group_by: "comment")

          assert_response :success
          assert_select "article.comment", count: 1
        end

        should "only keep the page and group_by params in the login links for anonymous users" do
          create(:comment)
          get comments_path(group_by: "comment", page: 1, limit: 10)

          assert_response :success
          assert_select "a.comment-upvote-link[href=?]", login_path(url: comments_path(group_by: "comment", page: 1))
        end

        should "leave invalid page params out of the login links for anonymous users" do
          create(:comment)
          get comments_path(group_by: "comment", page: "1#{"x" * 200}")

          assert_response :success
          assert_select "a.comment-upvote-link[href=?]", login_path(url: comments_path(group_by: "comment"))
        end

        should "keep sequential page params in the login links for anonymous users" do
          comment = create(:comment)
          get comments_path(group_by: "comment", page: "b#{comment.id + 1}")

          assert_response :success
          assert_select "a.comment-upvote-link[href=?]", login_path(url: comments_path(group_by: "comment", page: "b#{comment.id + 1}"))
        end

        should "not return more than 200 comments per page in HTML, or 1000 in the API" do
          comment = create(:comment)
          Comment.insert_all!(Array.new(200) { comment.attributes.except("id") }) # rubocop:disable Rails/SkipsModelValidations

          get comments_path(group_by: "comment", limit: 1000), as: :json
          assert_response :success
          assert_equal(201, response.parsed_body.size)

          get comments_path(group_by: "comment", limit: 1000)
          assert_response :success
          assert_select "article.comment", count: 200

          get comments_path(limit: 1000, format: :atom)
          assert_response :success
          assert_equal(200, Nokogiri::XML(response.body).remove_namespaces!.xpath("//entry").size)
        end

        should "be the default for .json" do
          comment = create(:comment)
          get comments_path, as: :json

          assert_response :success
          assert_equal([comment.id], response.parsed_body.pluck("id"))
        end

        should "be the default for .xml" do
          comment = create(:comment)
          get comments_path(format: :xml)

          assert_response :success
          assert_equal([comment.id.to_s], response.parsed_body.xpath("/comments/comment/id").map(&:text))
        end
      end

      context "searching" do
        setup do
          @user_comment = create(:comment, created_at: 10.minutes.ago, updated_at: 3.minutes.ago, post: @post, score: 10, do_not_bump_post: true, creator: @user)
          @mod_comment = create(:comment, post: build(:post, tag_string: "touhou"), body: "blah", is_sticky: true, creator: @mod)
          @deleted_comment = create(:comment, creator: create(:user), is_deleted: true, is_sticky: true, do_not_bump_post: true, score: 10, body: "blah")
        end

        context "as a regular user" do
          comments = respond_to_search.as_user { @user }

          should comments.with_params(group_by: "comment").with { [@deleted_comment, @mod_comment, @user_comment] }
          should comments.search_params(body_matches: "blah").with { @mod_comment }
          should comments.search_params(score: 10).with { @user_comment }
          should comments.search_params(is_sticky: "true").with { @mod_comment }
          should comments.search_params(is_deleted: "true").with { @deleted_comment }
          should comments.search_params(do_not_bump_post: "true").with { @user_comment }
          should comments.search_params(is_edited: "true").with { @user_comment }
          should comments.search_params(is_edited: "false").with { [@deleted_comment, @mod_comment] }
          should comments.search_params(creator_name: -> { @deleted_comment.creator.name }).with { [] }

          should comments.with_params(group_by: "comment").search_params(order: "id_asc").with { [@user_comment, @mod_comment, @deleted_comment] }

          should "order comments by post" do
            @user_comment.update!(post: create(:post))

            get_auth comments_path(group_by: "comment", search: { order: "post_id" }), @user, as: :json
            assert_equal([@user_comment.id, @deleted_comment.id, @mod_comment.id], response.parsed_body.pluck("id"))
          end

          should "order comments by date" do
            @user_comment.update!(created_at: 1.hour.from_now, updated_at: 1.hour.ago)
            @mod_comment.update!(created_at: 1.hour.ago, updated_at: 2.hours.from_now)

            get_auth comments_path(group_by: "comment", search: { order: "created_at" }), @user, as: :json
            assert_equal([@user_comment.id, @deleted_comment.id, @mod_comment.id], response.parsed_body.pluck("id"))

            get_auth comments_path(group_by: "comment", search: { order: "created_at_asc" }), @user, as: :json
            assert_equal([@mod_comment.id, @deleted_comment.id, @user_comment.id], response.parsed_body.pluck("id"))

            get_auth comments_path(group_by: "comment", search: { order: "updated_at" }), @user, as: :json
            assert_equal([@mod_comment.id, @deleted_comment.id, @user_comment.id], response.parsed_body.pluck("id"))

            get_auth comments_path(group_by: "comment", search: { order: "updated_at_asc" }), @user, as: :json
            assert_equal([@user_comment.id, @deleted_comment.id, @mod_comment.id], response.parsed_body.pluck("id"))
          end
        end

        should "return an error for a numeric search with too many items" do
          get comments_path(format: :json), params: { group_by: "comment", search: { id: (1..(Searchable::ValueParser::MAX_ITEMS + 1)).to_a.join(",") }}

          assert_response 422
          assert_equal("Can't search for more than 1000 items in a list", response.parsed_body["message"])
        end

        should "return an error for a numeric search with an invalid value" do
          get comments_path(format: :json), params: { group_by: "comment", search: { score: "foo" }}

          assert_response 422
          assert_equal("'foo' is not a valid integer", response.parsed_body["message"])

          get comments_path(format: :json), params: { group_by: "comment", search: { score_not: "foo" }}

          assert_response 422
          assert_equal("'foo' is not a valid integer", response.parsed_body["message"])
        end

        should "search dates by age with every operator" do
          get comments_path(format: :json), params: { group_by: "comment", search: { created_at_lt: "1w" }}

          assert_response 200
          assert_not_empty(response.parsed_body)

          get comments_path(format: :json), params: { group_by: "comment", search: { created_at_gt: "1w" }}

          assert_response 200
          assert_empty(response.parsed_body)

          get comments_path(format: :json), params: { group_by: "comment", search: { created_at_not: "<1w" }}

          assert_response 200
          assert_empty(response.parsed_body)
        end

        should "return an error for a date comparison with an invalid value" do
          get comments_path(format: :json), params: { group_by: "comment", search: { created_at_gt: "foo" }}

          assert_response 422
          assert_equal("created_at_gt must be a date, like 2021-11-05", response.parsed_body["message"])
        end

        context "as the creator of a deleted comment" do
          comments = respond_to_search.as_user { @deleted_comment.creator }

          should comments.with_params(group_by: "comment").with { [@deleted_comment, @mod_comment, @user_comment] }
          should comments.search_params(body_matches: "blah").with { @mod_comment }
          should comments.search_params(score: 10).with { @user_comment }
          should comments.search_params(is_sticky: "true").with { @mod_comment }
          should comments.search_params(is_deleted: "true").with { @deleted_comment }
          should comments.search_params(do_not_bump_post: "true").with { @user_comment }
          should comments.search_params(is_edited: "true").with { @user_comment }
          should comments.search_params(is_edited: "false").with { [@deleted_comment, @mod_comment] }
          should comments.search_params(creator_name: -> { @deleted_comment.creator.name }).with { @deleted_comment }
        end

        context "as a moderator" do
          comments = respond_to_search.as_user { @mod }

          should comments.with_params(group_by: "comment").with { [@deleted_comment, @mod_comment, @user_comment] }
          should comments.search_params(body_matches: "blah").with { [@deleted_comment, @mod_comment] }
          should comments.search_params(score: 10).with { [@deleted_comment, @user_comment] }
          should comments.search_params(is_sticky: "true").with { [@deleted_comment, @mod_comment] }
          should comments.search_params(is_deleted: "true").with { @deleted_comment }
          should comments.search_params(do_not_bump_post: "true").with { [@deleted_comment, @user_comment] }
          should comments.search_params(is_edited: "true").with { @user_comment }
          should comments.search_params(is_edited: "false").with { [@deleted_comment, @mod_comment] }
          should comments.search_params(creator_name: -> { @deleted_comment.creator.name }).with { @deleted_comment }
        end

        context "using includes" do
          should respond_to_search(post_id: -> { @post.id }).with { @user_comment }
          should respond_to_search(post_tags_match: "touhou").with { @mod_comment }
          should respond_to_search(creator_name: -> { @user.name }).with { @user_comment }
          should respond_to_search(creator: { level: User::Levels::MODERATOR }).with { @mod_comment }
        end
      end

      context "for atom feeds" do
        should "return 406 for a single comment" do
          get comment_path(create(:comment, post: @post), format: :atom)
          assert_response 406
        end

        should "list the comments in the atom feed" do
          @comment = create(:comment, post: @post)
          get comments_path(format: "atom")

          assert_response :success
          assert_select "entry content", text: /#{@comment.body}/
        end

        should "use full URLs for links in comments" do
          create(:comment, post: @post, body: 'post #1 "posts":/posts "x"://example.com')
          get comments_path(format: "atom")

          links = Nokogiri::HTML5.fragment(response.parsed_body.at_css("entry content").text).css("a.dtext-link").pluck("href")
          assert_equal([post_url(1), posts_url, "http://example.com"], links)
        end

        should "use full URLs for embedded images in comments" do
          create(:comment, post: @post, body: "!post ##{@post.id}")
          get comments_path(format: "atom")

          links = Nokogiri::HTML5.fragment(response.parsed_body.at_css("entry content").text).css(".media-embed-image a").pluck("href")
          assert_equal([post_url(@post)], links)
        end

        should "title entries with the post's characters, copyrights and artists" do
          create(:tag, name: "cirno", category: Tag.categories.character)
          create(:tag, name: "touhou", category: Tag.categories.copyright)
          create(:tag, name: "bkub", category: Tag.categories.artist)
          @post.update!(tag_string: "cirno touhou bkub solo")
          @comment = create(:comment, post: @post)
          get comments_path(format: "atom"), params: { search: { post_id: @post.id }}

          assert_response :success
          assert_equal(["@#{@comment.creator.name} on post ##{@post.id} (cirno (touhou) drawn by bkub)"], response.parsed_body.css("entry title").map(&:text))
        end

        should "not show deleted comments to users who can't see them" do
          @comment = create(:comment, post: @post, body: "secret deleted comment", is_deleted: true)

          get comments_path(format: "atom")
          assert_response :success
          assert_equal(0, response.parsed_body.css("entry").size)
          assert_not_includes(response.body, "secret deleted comment")

          get_auth comments_path(format: "atom"), create(:moderator_user)
          assert_equal(1, response.parsed_body.css("entry").size)
        end

        should "not show comments on restricted posts" do
          @post.update!(is_banned: true)
          @comment = create(:comment, post: @post)

          get comments_path(format: "atom")
          assert_response :success
          assert_equal(0, response.parsed_body.css("entry").size)
        end
      end
    end

    context "search action" do
      should "render" do
        get search_comments_path
        assert_redirected_to comments_path(group_by: "comment")
      end
    end

    context "show action" do
      should "render" do
        @comment = create(:comment, post: @post)
        get comment_path(@comment.id)
        assert_redirected_to post_path(@comment.post, anchor: "comment_#{@comment.id}")
      end

      context "for a deleted comment" do
        should "show the creator, but not the body, to the creator themselves" do
          comment = create(:comment, is_deleted: true)
          get_auth comment_path(comment), comment.creator, as: :json

          assert_response :success
          assert_equal(comment.creator_id, response.parsed_body["creator_id"])
          assert_nil(response.parsed_body["body"])
        end

        should "not show the creator, updater, or body to non-Moderators" do
          @comment = create(:comment, post: @post, is_deleted: true)
          get comment_path(@comment.id), as: :json

          assert_response :success
          assert_equal(@comment.id, response.parsed_body["id"])
          assert_nil(response.parsed_body["creator_id"])
          assert_nil(response.parsed_body["updater_id"])
          assert_nil(response.parsed_body["body"])
        end
      end
    end

    context "edit action" do
      should "render for the creator" do
        @comment = create(:comment)
        get_auth edit_comment_path(@comment.id), @comment.creator

        assert_response :success
        assert_select "textarea[name='comment[body]']", text: @comment.body
      end

      should "render for a moderator" do
        @comment = create(:comment)
        get_auth edit_comment_path(@comment.id), @mod

        assert_response :success
        assert_select "textarea[name='comment[body]']", text: @comment.body
      end

      should "not render for anyone else" do
        @comment = create(:comment)
        get_auth edit_comment_path(@comment.id), create(:user)

        assert_response 403
      end

      should "render the edit form for an xhr request" do
        @comment = create(:comment, body: "the original comment")
        get_auth edit_comment_path(@comment.id), @comment.creator, xhr: true

        assert_response :success
        assert_equal "text/javascript", response.media_type
        assert_includes response.body, "the original comment"
        assert_includes response.body, 'name=\"cancel\"'
      end

      should "not render the edit form for an xhr request from anyone else" do
        @comment = create(:comment)
        get_auth edit_comment_path(@comment.id), create(:user), xhr: true

        assert_response 403
      end

      should "not render the edit form for an xhr request from a banned creator" do
        @comment = create(:comment, creator: create(:banned_user))
        get_auth edit_comment_path(@comment.id), @comment.creator, xhr: true

        assert_response 403
      end

      should "not render the edit form for an xhr request from an anonymous user" do
        @comment = create(:comment)
        get edit_comment_path(@comment.id), xhr: true

        assert_response 403
      end
    end

    context "update action" do
      setup do
        @comment = create(:comment, post: @post)
      end

      context "when updating another user's comment" do
        should "succeed if updater is a moderator" do
          put_auth comment_path(@comment.id), @mod, params: { comment: { body: "abc" }}, xhr: true

          assert_response :success
          assert_equal("abc", @comment.reload.body)
          assert_match(/updated comment ##{@comment.id}/, ModAction.last.description)
          assert_equal(@comment, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
          assert_equal(@mod, @comment.updater)
        end

        should "fail if updater is not a moderator" do
          @comment = create(:comment)
          put_auth comment_path(@comment.id), @user, params: { comment: { body: "abc" }}, xhr: true

          assert_response 403
          assert_not_equal("abc", @comment.reload.body)
        end

        should "fail if the updater is not the comment creator" do
          @comment = create(:comment, creator: create(:user), updater: @user)
          put_auth comment_path(@comment.id), @user, params: { comment: { body: "abc" }}, xhr: true

          assert_response 403
          assert_not_equal("abc", @comment.reload.body)
        end
      end

      context "when stickying a comment" do
        should "succeed if updater is a moderator" do
          put_auth comment_path(@comment.id), @mod, params: { comment: { is_sticky: true }}, xhr: true

          assert_response :success
          assert_equal(true, @comment.reload.is_sticky)
          assert_match(/updated comment ##{@comment.id}/, ModAction.last.description)
          assert_equal(@comment, ModAction.last.subject)
          assert_equal(@mod, ModAction.last.creator)
          assert_equal(@mod, @comment.updater)
        end

        should "fail if updater is not a moderator" do
          put_auth comment_path(@comment.id), @comment.creator, params: { comment: { is_sticky: true }}, xhr: true

          assert_response 403
          assert_equal(false, @comment.reload.is_sticky)
        end
      end

      context "for a deleted comment" do
        should "not allow the creator to edit the comment" do
          @comment.update!(is_deleted: true)
          put_auth comment_path(@comment.id), @comment.creator, params: { comment: { body: "blah" }}, xhr: true

          assert_response 403
          assert_not_equal("blah", @comment.reload.body)
        end

        should "not allow the creator to undelete and edit the comment" do
          @comment.update!(is_deleted: true)
          put_auth comment_path(@comment.id), @comment.creator, params: { comment: { body: "blah", is_deleted: false }}, xhr: true

          assert_response 403
          assert_equal(true, @comment.reload.is_deleted?)
          assert_not_equal("blah", @comment.body)
        end

        should "allow a moderator to undelete the comment" do
          @comment.update!(is_deleted: true)
          put_auth comment_path(@comment.id), create(:moderator_user), params: { comment: { is_deleted: false }}, xhr: true

          assert_response :success
          assert_equal(false, @comment.reload.is_deleted?)
        end
      end

      should "update the body" do
        put_auth comment_path(@comment.id), @comment.creator, params: { comment: { body: "abc" }}, xhr: true

        assert_response :success
        assert_equal("abc", @comment.reload.body)
        assert_equal(0, ModAction.count)
      end

      should "allow changing the body and and deleting the comment at the same time" do
        put_auth comment_path(@comment.id), @comment.creator, params: { comment: { body: "herp derp", is_deleted: true }}, xhr: true

        assert_response :success
        assert_equal("herp derp", @comment.reload.body)
        assert_equal(true, @comment.is_deleted)
        assert_equal(0, ModAction.count)
      end

      should "not allow changing do_not_bump_post or post_id" do
        @another_post = as(@user) { create(:post) }

        put_auth comment_path(@comment.id), @comment.creator, params: { comment: { do_not_bump_post: true }}
        assert_response 403
        assert_equal(false, @comment.reload.do_not_bump_post)

        put_auth comment_path(@comment.id), @comment.creator, params: { comment: { post_id: @another_post.id }}
        assert_response 403
        assert_equal(@post.id, @comment.reload.post_id)
      end
    end

    context "new action" do
      should "render" do
        get_auth new_comment_path, @user
        assert_response :success
        assert_select "button[name=cancel]", false
      end

      should "work when quoting a post" do
        @comment = create(:comment)
        get_auth new_comment_path(id: @comment.id), @user, xhr: true
        assert_response :success
        assert_equal("text/javascript", response.media_type)
      end

      should "not allow quoting a deleted comment" do
        @comment = create(:comment, is_deleted: true)
        get_auth new_comment_path(id: @comment.id), @user
        assert_response 403
      end

      should "return 400 for an id param that is an array or hash" do
        get_auth new_comment_path(id: [create(:comment).id]), @user
        assert_response 400

        get_auth new_comment_path(id: { a: create(:comment).id }), @user
        assert_response 400
      end
    end

    context "create action" do
      should "return an error for a missing body" do
        assert_no_difference("Comment.count") do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id }}, as: :json
        end

        assert_response 422
      end

      should "create a comment" do
        assert_difference("Comment.count", 1) do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "blah" }}
        end
        comment = Comment.last
        assert_redirected_to post_path(comment.post)
      end

      should "not allow commenting on nonexistent posts" do
        assert_difference("Comment.count", 0) do
          post_auth comments_path, @user, params: { comment: { post_id: -1, body: "blah" }}
        end
        assert_response :success
      end

      should "return an error for a nonexistent post when the comment embeds an image" do
        assert_no_difference("Comment.count") do
          post_auth comments_path, @user, params: { comment: { post_id: -1, body: "!post ##{@post.id}" }}, as: :json
        end

        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "post"))
      end

      should "not allow commenting on banned posts" do
        @post.update!(is_banned: true)

        assert_no_difference("Comment.count") do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "blah" }}
        end
        assert_response 403
      end

      should "allow approvers to comment on banned posts" do
        @post.update!(is_banned: true)

        assert_difference("Comment.count", 1) do
          post_auth comments_path, create(:approver), params: { comment: { post_id: @post.id, body: "blah" }}
        end
      end

      should "not allow banned users to comment" do
        assert_no_difference("Comment.count") do
          post_auth comments_path, create(:banned_user), params: { comment: { post_id: @post.id, body: "blah" }}
        end
        assert_response 403
      end

      should "keep the comment text when the comment is invalid" do
        body = "too many images\n!post ##{@post.id}\n!post ##{@post.id}"

        assert_no_difference("Comment.count") do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: body }}
        end

        assert_response :success
        assert_select "textarea[name='comment[body]']", text: body
        assert_select ".notice-error", text: /can't include more than 1 image/

        get post_path(@post)
        assert_response :success
        assert_select "#notice", text: /can't include more than 1 image/, count: 0
      end

      context "that mentions a user" do
        setup do
          Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
          @user2 = create(:user)
        end

        should "charge the mention limit once" do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "hi @#{@user2.name}" }}

          assert_redirected_to post_path(@post)
          assert_in_delta(Mentionable::MENTION_BURST - 1, RateLimit.find_by!(action: "mentions", key: @user.cache_key).points, 0.1)
        end

        should "not charge the mention limit if the comment is invalid" do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "hi @#{@user2.name}\n!post ##{@post.id}\n!post ##{@post.id}" }}

          assert_response :success
          assert_nil(RateLimit.find_by(action: "mentions", key: @user.cache_key))
        end
      end

      should "not allow members to create sticky comments" do
        assert_no_difference("Comment.count") do
          post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "blah", is_sticky: true }}
        end
        assert_response 403
      end

      should "rate limit new comments by experience" do
        post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "blah" }}
        assert_rate_limit("comments:create", per_minute: 0.5, burst: 2)

        travel(25.hours)
        post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "blah" }}
        assert_rate_limit("comments:create", per_minute: 1, burst: 3)
      end

      should "rate limit invalid comments separately" do
        post_auth comments_path, @user, params: { comment: { post_id: @post.id, body: "" }}
        assert_rate_limit("comments:create:invalid", per_minute: 60, burst: 1)
      end
    end

    context "destroy action" do
      should "allow users to delete their own comments" do
        @comment = create(:comment, post: @post)
        delete_auth comment_path(@comment.id), @comment.creator

        assert_redirected_to @comment
        assert_equal(true, @comment.reload.is_deleted)
        assert_equal(@comment.creator, @comment.updater)
        assert_equal(0, ModAction.count)
      end

      should "allow moderators to delete comments" do
        @comment = create(:comment, post: @post)
        delete_auth comment_path(@comment.id), @mod

        assert_redirected_to @comment
        assert_equal(true, @comment.reload.is_deleted)
        assert_match(/deleted comment ##{@comment.id}/, ModAction.last.description)
        assert_equal(@comment, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
        assert_equal(@mod, @comment.updater)
      end

      should "not allow users to delete other users' comments" do
        @comment = create(:comment, post: @post)
        delete_auth comment_path(@comment.id), create(:user)

        assert_response 403
        assert_equal(false, @comment.reload.is_deleted?)
      end

      should "mark all pending moderation reports against the comment as handled" do
        @comment = create(:comment, post: @post)
        report1 = create(:moderation_report, model: @comment, status: :pending)
        report2 = create(:moderation_report, model: @comment, status: :rejected, updater: create(:user))
        delete_auth comment_path(@comment.id), @mod

        assert_redirected_to @comment
        assert_equal(true, @comment.reload.is_deleted)
        assert_equal(true, report1.reload.handled?)
        assert_equal(true, report2.reload.rejected?)
        assert_equal(1, ModAction.moderation_report_handled.where(creator: @mod).count)
      end
    end

    context "undelete action" do
      should "allow Moderators to undelete comments" do
        @comment = create(:comment, post: @post, is_deleted: true)
        post_auth undelete_comment_path(@comment.id), @mod

        assert_redirected_to(@comment)
        assert_equal(false, @comment.reload.is_deleted)
        assert_match(/updated comment ##{@comment.id}/, ModAction.last.description)
        assert_equal(@comment, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
        assert_equal(@mod, @comment.updater)
      end

      should "not allow normal Members to undelete their own comments" do
        @comment = create(:comment, post: @post, is_deleted: true)
        post_auth undelete_comment_path(@comment.id), @comment.creator

        assert_response 403
        assert(@comment.reload.is_deleted?)
      end
    end
  end
end
