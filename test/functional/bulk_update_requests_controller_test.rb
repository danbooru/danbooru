require "test_helper"

class BulkUpdateRequestsControllerTest < ActionDispatch::IntegrationTest
  # Approve the BUR through the controller, and assert that it was approved and processed.
  #
  # @rbs bur: BulkUpdateRequest | String -- the BUR, or a script to create a new BUR from
  def assert_approve_succeeds(bur, approver)
    bur = create(:bulk_update_request, script: bur) if bur.is_a?(String)
    perform_enqueued_jobs { post_auth approve_bulk_update_request_path(bur), approver }

    assert_redirected_to bulk_update_request_path(bur)
    assert_equal("approved", bur.reload.status)
    assert_equal(approver, bur.approver)
    bur
  end

  # Try to approve the BUR through the controller, and assert that it was refused and left pending.
  #
  # @rbs bur: BulkUpdateRequest | String -- the BUR, or a script to create a new BUR from
  # @rbs error: String? -- the expected error notice. If given, the request is made as JS so the notice can be checked.
  def assert_approve_fails(bur, approver, error = nil)
    bur = create(:bulk_update_request, script: bur) if bur.is_a?(String)
    format = error.present? ? :js : nil
    perform_enqueued_jobs { post_auth approve_bulk_update_request_path(bur, format: format), approver }

    if error.present?
      assert_js_notice(:error, error)
    else
      assert_response 403
    end
    assert_equal("pending", bur.reload.status)
    bur
  end

  context "BulkUpdateRequestsController" do
    setup do
      @user = create(:user)
      @builder = create(:builder_user)
      @mod = create(:mod_user)
      @admin = create(:admin_user)
      as(@admin) { @forum_topic = create(:forum_topic, category_id: 0) }
      as(@user) { @bulk_update_request = create(:bulk_update_request, user: @user, forum_topic: @forum_topic, script: "create alias aaa -> bbb") }
    end

    context "#new" do
      should "render" do
        get_auth new_bulk_update_request_path, @user

        assert_response :success
        assert_select "textarea[name='bulk_update_request[script]']"
      end
    end

    context "#edit" do
      should "render" do
        get_auth edit_bulk_update_request_path(@bulk_update_request), @user

        assert_response :success
        assert_select "textarea[name='bulk_update_request[script]']", text: @bulk_update_request.script
      end
    end

    context "the request form" do
      should "say which topic a new request will be attached to" do
        get_auth new_bulk_update_request_path(bulk_update_request: { forum_topic_id: @forum_topic.id }), @user

        assert_response :success
        assert_select "p", text: /This request will be attached to/
        assert_select "a[href='#{forum_topic_path(@forum_topic)}']", text: "topic ##{@forum_topic.id}: #{@forum_topic.title}"
        assert_select "input[type=hidden][name='bulk_update_request[forum_topic_id]'][value='#{@forum_topic.id}']"
        assert_select "input[name='bulk_update_request[title]']", count: 0
      end

      should "ask for a title for a request that isn't attached to a topic" do
        get_auth new_bulk_update_request_path, @user

        assert_response :success
        assert_select "input[name='bulk_update_request[title]']"
        assert_select "input[name='bulk_update_request[forum_topic_id]']", count: 0
      end

      should "only let admins move a request to another topic" do
        get_auth edit_bulk_update_request_path(@bulk_update_request), @user
        assert_response :success
        assert_select "input[name='bulk_update_request[title]']", count: 0
        assert_select "input[name='bulk_update_request[forum_topic_id]']", count: 0

        get_auth edit_bulk_update_request_path(@bulk_update_request), @admin
        assert_response :success
        assert_select "input[name='bulk_update_request[forum_topic_id]'][value='#{@forum_topic.id}']"
      end
    end

    context "#create" do
      should "allow a title and reason that are numbers" do
        post_auth bulk_update_requests_path, @user, params: { bulk_update_request: { title: 123, reason: 456, script: "create alias aaa -> bbb" }}, as: :json

        assert_response 201
        assert_equal("123", BulkUpdateRequest.last.forum_topic.title)
        assert_match(/456/, BulkUpdateRequest.last.forum_post.body)
      end

      should "create the request" do
        assert_difference("BulkUpdateRequest.count", 1) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request) }
          assert_redirected_to BulkUpdateRequest.last.forum_post
        end
      end

      should "fail for an invalid script" do
        assert_difference("BulkUpdateRequest.count", 0) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(script: "create alis gray -> grey") }
          assert_response :success
        end
      end

      should "show the forum post's error when the reason mentions too many users" do
        reason = 11.times.map { |i| "@user_#{i}" }.join(" ")

        assert_no_difference(["BulkUpdateRequest.count", "ForumTopic.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(reason: reason) }
        end

        assert_response :success
        assert_select "#notice", text: /can't mention more than 10 users/
        assert_select "#notice", text: /is invalid/, count: 0
      end

      should "show the forum post's error when the reason mentions too many users in an existing topic" do
        reason = 11.times.map { |i| "@user_#{i}" }.join(" ")

        assert_no_difference(["BulkUpdateRequest.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(reason: reason, forum_topic_id: @forum_topic.id) }
        end

        assert_response :success
        assert_select "#notice", text: /can't mention more than 10 users/
        assert_select "#notice", text: /is invalid/, count: 0
      end

      should "show the forum post's error when the user's mention limit is exhausted" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        RateLimit.create!(action: "mentions", key: @user.cache_key, points: 0, limited: false)

        assert_no_difference(["BulkUpdateRequest.count", "Dmail.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(reason: "hi @#{@mod.name}") }
        end

        assert_response :success
        assert_select "#notice", text: /mentioned too many users recently/
      end

      should "count requests that create a new topic against the user's forum topic limit" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        post_auth forum_topics_path, @user, params: { forum_topic: { title: "test", original_post_attributes: { body: "test" }}}

        assert_no_difference(["BulkUpdateRequest.count", "ForumTopic.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request) }
          assert_response 429
        end
      end

      should "count requests in an existing topic against the user's forum post limit" do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        2.times { post_auth forum_posts_path, @user, params: { forum_post: { topic_id: @forum_topic.id, body: "test" }} }

        assert_no_difference(["BulkUpdateRequest.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(forum_topic_id: @forum_topic.id) }
          assert_response 429
        end
      end

      should "not allow members to create requests in private topics" do
        @private_topic = create(:mod_up_forum_topic)

        assert_no_difference(["BulkUpdateRequest.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(forum_topic_id: @private_topic.id) }
          assert_response 403
        end
      end

      should "not allow members to create requests in locked topics" do
        @locked_topic = create(:forum_topic, is_locked: true)

        assert_no_difference(["BulkUpdateRequest.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(forum_topic_id: @locked_topic.id) }
          assert_response 403
        end
      end

      should "not allow banned users to create requests" do
        assert_no_difference(["BulkUpdateRequest.count", "ForumTopic.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path, create(:banned_user), params: { bulk_update_request: attributes_for(:bulk_update_request) }
          assert_response 403
        end
      end

      should "count requests by members against the forum limits, but not requests by builders" do
        post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request) }
        assert_rate_limit("forum_topics:create", per_minute: 1.0 / 3, burst: 1)

        post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(forum_topic_id: @forum_topic.id) }
        assert_rate_limit("forum_posts:create", per_minute: 0.5, burst: 2)

        post_auth bulk_update_requests_path, @builder, params: { bulk_update_request: attributes_for(:bulk_update_request) }
        assert_rate_limit("bulk_update_requests:write", per_minute: 1, burst: 20)
      end

      should "rate limit invalid requests separately" do
        post_auth bulk_update_requests_path, @user, params: { bulk_update_request: attributes_for(:bulk_update_request).merge(script: "create alis gray -> grey") }
        assert_rate_limit("bulk_update_requests:write:invalid", per_minute: 60, burst: 1)
      end

      should "keep the title and reason when the script is invalid" do
        post_auth bulk_update_requests_path, @user, params: { bulk_update_request: { title: "My title", reason: "My reason", script: "blah" }}

        assert_select "form[action='#{bulk_update_requests_path}'] textarea[name='bulk_update_request[script]']", text: "blah"
        assert_select "input[name='bulk_update_request[title]'][value='My title']"
        assert_select "textarea[name='bulk_update_request[reason]']", text: "My reason"
      end

      should "not create anything when the topic is deleted" do
        topic = as(@admin) { create(:forum_topic, is_deleted: true) }

        assert_no_difference(["BulkUpdateRequest.count", "ForumPost.count"]) do
          post_auth bulk_update_requests_path(format: :json), @user, params: { bulk_update_request: { forum_topic_id: topic.id, reason: "bar", script: "alias aaa -> bbb" }}
        end

        assert_response 422
      end

      should "accept a script that was rejected earlier once it becomes valid" do
        params = { bulk_update_request: { title: "foo", reason: "bar", script: "remove alias aaa -> bbb" }}

        post_auth bulk_update_requests_path(format: :json), @builder, params: params
        assert_response 422
        assert_equal(["Can't remove alias [[aaa]] -> [[bbb]] (alias doesn't exist)"], response.parsed_body.dig("errors", "base"))

        create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb")
        post_auth bulk_update_requests_path(format: :json), @builder, params: params
        assert_response 201
      end

      should "say that the reason is too long when a bulk update request's reason has too many lines" do
        params = attributes_for(:bulk_update_request).merge(reason: "a\r\n" * 1001)
        assert_no_difference(["BulkUpdateRequest.count", "ForumTopic.count"]) do
          post_auth bulk_update_requests_path, @user, params: { bulk_update_request: params }
        end

        assert_select ".bulk_update_request_reason .error, .bulk_update_request_reason.field_with_errors, #notice", text: /can't be more than 1000 lines long/
      end

      should "send mention dmails once for the reason, and not again when the request is edited or rejected" do
        author = create(:user)
        bobby = create(:user, name: "bobby")
        post_auth bulk_update_requests_path, author, params: { bulk_update_request: { title: "foo", script: "create alias aaa -> bbb", reason: "hey @bobby" }}
        bur = BulkUpdateRequest.last
        assert_equal(1, bobby.dmails.count)

        put_auth bulk_update_request_path(bur), author, params: { bulk_update_request: { script: "create alias aaa -> ccc" }}
        assert_equal("create alias aaa -> ccc", bur.reload.script)

        delete_auth bulk_update_request_path(bur), @admin
        assert_equal("rejected", bur.reload.status)
        assert_match(/rejected by @#{@admin.name}/, bur.forum_topic.forum_posts.last.body)
        assert_equal(1, bobby.dmails.count)
        assert_equal(0, @admin.dmails.count)
      end

      should "not mark the new topic as unread for the user who created the request" do
        user, other_user = create_list(:gold_user, 2, last_forum_read_at: Time.zone.now)
        post_auth bulk_update_requests_path, user, params: { bulk_update_request: { title: "foo", script: "create alias aaa -> bbb", reason: "test" }}
        follow_redirect!
        follow_redirect!
        assert_response :success
        assert_equal(forum_topic_path(ForumTopic.last), path)

        get_auth forum_topics_path, user
        assert_select "a.topic-status.new", count: 0
        assert_select "#nav a", text: "Forum"
        assert_select "#nav a.forum-updated", count: 0

        get_auth forum_topics_path, other_user
        assert_select "a.topic-status.new", count: 1
        assert_select "#nav a.forum-updated", count: 1
      end

      should "return an error for a topic ID that isn't a whole number" do
        topic = create(:forum_topic)

        assert_no_difference(["BulkUpdateRequest.count", "ForumTopic.count"]) do
          post_auth bulk_update_requests_path(format: :json), @user, params: { bulk_update_request: { title: "x", reason: "x", script: "alias foo -> bar", forum_topic_id: "#{topic.id}abc" }}
        end

        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "forum_topic"))
      end

      should "show an error for an alias of a very long tag" do
        post_auth bulk_update_requests_path(format: :json), @user, params: { bulk_update_request: { title: "x", reason: "x", script: "alias #{"a" * 9000} -> bar" }}

        assert_response 422
        assert_match(/cannot be more than 170 characters long/, response.parsed_body.dig("errors", "base").to_s)
      end
    end

    context "#update" do
      should "not remove a request from its topic when given an ID that isn't a whole number" do
        topic = @bulk_update_request.forum_topic
        forum_post = @bulk_update_request.forum_post

        put_auth bulk_update_request_path(@bulk_update_request, format: :json), @admin, params: { bulk_update_request: { forum_topic_id: "#{topic.id}abc", forum_post_id: "#{forum_post.id}abc" }}

        assert_response 422
        assert_equal(topic, @bulk_update_request.reload.forum_topic)
        assert_equal(forum_post, @bulk_update_request.forum_post)

        put_auth bulk_update_request_path(@bulk_update_request), @admin, params: { bulk_update_request: { forum_topic_id: false, forum_post_id: false }}, as: :json

        assert_response 422
        assert_equal(topic, @bulk_update_request.reload.forum_topic)
        assert_equal(forum_post, @bulk_update_request.forum_post)
      end

      should "allow admins to update other people's requests" do
        put_auth bulk_update_request_path(@bulk_update_request.id), create(:admin_user), params: { bulk_update_request: { script: "create alias zzz -> 222" }}
        assert_redirected_to bulk_update_request_path(@bulk_update_request)
        assert_equal("create alias zzz -> 222", @bulk_update_request.reload.script)
      end

      should "not allow builders to update other people's requests" do
        put_auth bulk_update_request_path(@bulk_update_request.id), create(:builder_user), params: { bulk_update_request: { script: "create alias zzz -> 222" }}
        assert_response 403
        assert_equal("create alias aaa -> bbb", @bulk_update_request.reload.script)
      end

      should "not allow members to update other people's requests" do
        put_auth bulk_update_request_path(@bulk_update_request.id), create(:user), params: { bulk_update_request: { script: "create alias zzz -> 222" }}
        assert_response 403
        assert_equal("create alias aaa -> bbb", @bulk_update_request.reload.script)
      end

      should "allow users to update their own request when it has <5 votes" do
        4.times { create(:forum_post_vote, forum_post: @bulk_update_request.forum_post, creator: build(:user), score: 1) }
        put_auth bulk_update_request_path(@bulk_update_request.id), @user, params: { bulk_update_request: { script: "create alias zzz -> 222" }}
        assert_redirected_to bulk_update_request_path(@bulk_update_request)
        assert_equal("create alias zzz -> 222", @bulk_update_request.reload.script)
      end

      should "let the request's forum post be found by the tags in the new script" do
        put_auth bulk_update_request_path(@bulk_update_request), @user, params: { bulk_update_request: { script: "create alias yyy -> zzz" }}

        get forum_posts_path(search: { linked_to: "yyy" }), as: :json
        assert_response :success
        assert_equal([@bulk_update_request.forum_post_id], response.parsed_body.pluck("id"))
      end

      should "not allow users to update their own request when it has 5 votes or more" do
        5.times { create(:forum_post_vote, forum_post: @bulk_update_request.forum_post, creator: build(:user), score: 1) }
        put_auth bulk_update_request_path(@bulk_update_request.id), @user, params: { bulk_update_request: { script: "create alias zzz -> 222" }}
        assert_response 403
        assert_equal("create alias aaa -> bbb", @bulk_update_request.reload.script)
      end

      should "allow users to reject their own request when it has 5 votes or more" do
        5.times { create(:forum_post_vote, forum_post: @bulk_update_request.forum_post, creator: build(:user), score: 1) }
        delete_auth bulk_update_request_path(@bulk_update_request.id), @user
        assert_redirected_to bulk_update_request_path(@bulk_update_request)
        assert_equal("rejected", @bulk_update_request.reload.status)
      end

      should "not allow users to update their own request if it's approved while updating it" do
        stale_bur = BulkUpdateRequest.find(@bulk_update_request.id)
        @bulk_update_request.update!(status: "processing", approver: @admin)
        BulkUpdateRequest.stubs(:find).with(@bulk_update_request.id.to_s).returns(stale_bur)

        put_auth bulk_update_request_path(@bulk_update_request.id), @user, params: { bulk_update_request: { script: "create alias zzz -> 222" }}
        assert_response 403
        assert_equal("create alias aaa -> bbb", @bulk_update_request.reload.script)
      end

      should "fail for an invalid script" do
        put_auth bulk_update_request_path(@bulk_update_request.id), @user, params: { bulk_update_request: { script: "create alis gray -> grey" }}
        assert_response :success
        assert_equal("create alias aaa -> bbb", @bulk_update_request.reload.script)
      end

      should "not allow members to move their own request to another topic" do
        put_auth bulk_update_request_path(@bulk_update_request.id), @user, params: { bulk_update_request: { forum_topic_id: create(:forum_topic).id }}
        assert_response 403
        assert_equal(@forum_topic, @bulk_update_request.reload.forum_topic)
      end

      should "rate limit edits by level and experience" do
        builder_request = create(:bulk_update_request, user: @builder)

        put_auth bulk_update_request_path(@bulk_update_request), @admin, params: { bulk_update_request: { script: "create alias aaa -> ccc" }}
        assert_rate_limit("bulk_update_requests:write", per_minute: 60, burst: 50)

        put_auth bulk_update_request_path(builder_request), @builder, params: { bulk_update_request: { script: "create alias aaa -> ddd" }}
        assert_rate_limit("bulk_update_requests:write", per_minute: 1, burst: 20)

        put_auth bulk_update_request_path(@bulk_update_request), @user, params: { bulk_update_request: { script: "create alias aaa -> eee" }}
        assert_rate_limit("bulk_update_requests:write", per_minute: 1, burst: 5)

        travel(5.hours)
        put_auth bulk_update_request_path(@bulk_update_request), @user, params: { bulk_update_request: { script: "create alias aaa -> fff" }}
        assert_rate_limit("bulk_update_requests:write", per_minute: 1, burst: 20)
      end
    end

    context "#index" do
      setup do
        @other_bur = create(:bulk_update_request, user: @builder, script: "create alias cirno -> 9")
        @rejected_bur = create(:bulk_update_request, status: "rejected")
        @approved_bur = create(:bulk_update_request, status: "approved", approver: @admin)
      end

      should "return 422 for true/false params that aren't true or false" do
        get bulk_update_requests_path, params: { search: { can_approve: "abc" }}, as: :json
        assert_response 422
        assert_equal("can_approve must be true or false", response.parsed_body["message"])
      end

      should "list the requests and their status" do
        get bulk_update_requests_path

        assert_response :success
        assert_select "#bulk-update-request-#{@other_bur.id}", text: /cirno/
        assert_select "#bulk-update-request-#{@rejected_bur.id}", text: /rejected/i
        assert_select "#bulk-update-request-#{@approved_bur.id}", text: /approved/i
      end

      should respond_to_search.with { [@approved_bur, @rejected_bur, @other_bur, @bulk_update_request] }
      should respond_to_search(order: "id_desc").with { [@approved_bur, @rejected_bur, @other_bur, @bulk_update_request] }
      should respond_to_search(status: "pending").with { [@other_bur, @bulk_update_request] }
      should respond_to_search(status: "approved,rejected").with { [@approved_bur, @rejected_bur] }
      should respond_to_search(status: "approved rejected").with { [@approved_bur, @rejected_bur] }
      should respond_to_search(status: %w[approved rejected]).with { [@approved_bur, @rejected_bur] }
      should respond_to_search(script_matches: "cirno -> 9").with { @other_bur }
      should respond_to_search(tags_include_any: "cirno").with { @other_bur }
      should respond_to_search(score: "99999999999999999999").with { [] }
      should respond_to_search(score: "-99999999999999999999").with { [] }
      should respond_to_search(order: "id_asc").with { [@bulk_update_request, @other_bur, @rejected_bur, @approved_bur] }
      should respond_to_search(can_approve: "true").as_user { @admin }.with { [@other_bur, @bulk_update_request] }
      should respond_to_search(can_approve: "true", status: "rejected").as_user { @admin }.with { [] }

      should "order requests by when they were updated" do
        @other_bur.update!(updated_at: 1.hour.from_now)

        get bulk_update_requests_path(search: { order: "updated_at_desc" }), as: :json
        assert_equal([@other_bur.id, @approved_bur.id, @rejected_bur.id, @bulk_update_request.id], response.parsed_body.pluck("id"))

        get bulk_update_requests_path(search: { order: "updated_at_asc" }), as: :json
        assert_equal([@bulk_update_request.id, @rejected_bur.id, @approved_bur.id, @other_bur.id], response.parsed_body.pluck("id"))
      end

      context "using includes" do
        should respond_to_search(forum_topic_id: -> { @forum_topic.id }).with { @bulk_update_request }
        should respond_to_search(forum_topic: { category_id: 0 }).with { @bulk_update_request }
        should respond_to_search(user_id: -> { @user.id }).with { @bulk_update_request }
        should respond_to_search(user: { level: User::Levels::BUILDER }).with { @other_bur }
        should respond_to_search(has_approver: "true").with { @approved_bur }
        should respond_to_search(has_approver: "false").with { [@rejected_bur, @other_bur, @bulk_update_request] }
      end

      should "not show a BUR in a private topic to users who can't see the topic" do
        admin_topic = create(:forum_topic, title: "Secret admin topic", min_level: User::Levels::ADMIN)
        admin_bur = as(@admin) { create(:bulk_update_request, user: @admin, forum_topic: admin_topic, script: "create alias secret_a -> secret_b") }
        create(:forum_post_vote, forum_post: admin_bur.forum_post, creator: @admin, score: 1)

        get bulk_update_requests_path(search: { id: admin_bur.id }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth bulk_update_requests_path(search: { id: admin_bur.id }), @user
        assert_response :success
        assert_select "#bulk-update-request-#{admin_bur.id}", count: 0
        assert_not_includes(response.body, "Secret admin topic")

        get_auth bulk_update_requests_path(search: { id: admin_bur.id }), @mod
        assert_response :success
        assert_select "#bulk-update-request-#{admin_bur.id}", count: 0
        assert_not_includes(response.body, "Secret admin topic")

        get_auth bulk_update_requests_path(search: { id: admin_bur.id }), @admin
        assert_response :success
        assert_select "#bulk-update-request-#{admin_bur.id}", count: 1
        assert_includes(response.body, "Secret admin topic")
        assert_includes(response.body, "+1 /")
      end

      should "not show a BUR without a forum post in a private topic to users who can't see the topic" do
        private_topic = create(:mod_up_forum_topic)
        private_bur = as(@mod) { create(:bulk_update_request, user: @mod, forum_topic: private_topic) }
        private_bur.update!(forum_post: nil)

        get_auth bulk_update_requests_path(search: { id: private_bur.id }), @user, as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth bulk_update_requests_path(search: { id: private_bur.id }), @mod, as: :json
        assert_response :success
        assert_equal([private_bur.id], response.parsed_body.pluck("id"))

        get_auth bulk_update_request_path(private_bur), @user, as: :json
        assert_response 403

        get_auth bulk_update_request_path(private_bur), @mod, as: :json
        assert_response :success
      end

      should "only show a BUR without a forum post in a deleted topic to moderators" do
        deleted_topic = create(:forum_topic)
        deleted_bur = as(@mod) { create(:bulk_update_request, user: @mod, forum_topic: deleted_topic) }
        deleted_bur.update!(forum_post: nil)
        deleted_topic.soft_delete!(updater: @mod)

        get_auth bulk_update_requests_path(search: { id: deleted_bur.id }), @user, as: :json
        assert_equal([], response.parsed_body)

        get_auth bulk_update_requests_path(search: { id: deleted_bur.id }), @mod, as: :json
        assert_equal([deleted_bur.id], response.parsed_body.pluck("id"))

        get_auth bulk_update_request_path(deleted_bur), @user, as: :json
        assert_response 403

        get_auth bulk_update_request_path(deleted_bur), @mod, as: :json
        assert_response :success
      end

      should "not show a BUR in a deleted topic to users who can't see deleted posts" do
        deleted_topic = create(:forum_topic, title: "Deleted topic title")
        deleted_bur = as(@mod) { create(:bulk_update_request, user: @mod, forum_topic: deleted_topic, script: "create alias del_a -> del_b") }
        create(:forum_post_vote, forum_post: deleted_bur.forum_post, creator: @mod, score: 1)
        deleted_topic.soft_delete!(updater: @mod)

        get bulk_update_requests_path(search: { id: deleted_bur.id })
        assert_response :success
        assert_select "#bulk-update-request-#{deleted_bur.id}", count: 0
        assert_not_includes(response.body, "Deleted topic title")
        assert_not_includes(response.body, "+1 /")

        get bulk_update_requests_path(search: { id: deleted_bur.id }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth bulk_update_requests_path(search: { id: deleted_bur.id }), @mod
        assert_response :success
        assert_select "#bulk-update-request-#{deleted_bur.id}", count: 1
        assert_includes(response.body, "Deleted topic title")
        assert_includes(response.body, "+1 /")
      end

      should "not allow searching by score for a BUR in a private or deleted topic" do
        deleted_topic = create(:forum_topic, title: "Deleted topic title")
        deleted_bur = as(@mod) { create(:bulk_update_request, user: @mod, forum_topic: deleted_topic, script: "create alias del_a -> del_b") }
        create(:forum_post_vote, forum_post: deleted_bur.forum_post, creator: @mod, score: 1)
        deleted_topic.soft_delete!(updater: @mod)

        get bulk_update_requests_path(search: { id: deleted_bur.id, score: 1 }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)

        get_auth bulk_update_requests_path(search: { id: deleted_bur.id, score: 1 }), @mod, as: :json
        assert_response :success
        assert_equal([deleted_bur.id], response.parsed_body.pluck("id"))
      end

      should "return nothing for a status that doesn't exist" do
        get bulk_update_requests_path(format: :json, search: { status: "foo" })
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "return an error for a status that isn't a list of names" do
        get bulk_update_requests_path(format: :json, search: { status: "," })
        assert_response 422
        assert_equal("status must be a list of names", response.parsed_body["message"])

        get bulk_update_requests_path(format: :json, search: { status: { x: "pending" }})
        assert_response 422
      end

      should "return an error for an array or hash in search[score]" do
        get bulk_update_requests_path(format: :json, search: { score: ["1"] })
        assert_response 422

        get bulk_update_requests_path(format: :json, search: { score: { x: "1" }})
        assert_response 422
      end

      should "not find unapproved bulk update requests by the name of a missing approver" do
        get bulk_update_requests_path(search: { approver_name: @admin.name }), as: :json
        assert_equal([@approved_bur.id], response.parsed_body.pluck("id"))

        get bulk_update_requests_path(search: { approver_name: "does_not_exist" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end
    end

    context "#show" do
      should "show the request" do
        get bulk_update_request_path(@bulk_update_request)

        assert_response :success
        assert_select "#c-bulk-update-requests", text: /create alias aaa\s+->\s+bbb/
      end

      should "link to the forum post and show its votes" do
        create(:forum_post_vote, forum_post: @bulk_update_request.forum_post, creator: @builder, score: 1)
        create(:forum_post_vote, forum_post: @bulk_update_request.forum_post, creator: @mod, score: 1)
        create(:forum_post_vote, forum_post: @bulk_update_request.forum_post, creator: @admin, score: -1)
        get bulk_update_request_path(@bulk_update_request)

        assert_response :success
        assert_select "tr", text: /Forum\s+#{@forum_topic.title}/ do
          assert_select "a[href=?]", forum_post_path(@bulk_update_request.forum_post)
        end
        assert_select "tr", text: %r{Votes\s+\+2 /\s+-1}
        assert_select "tr", text: /Approver/, count: 0
      end

      should "show the approver" do
        assert_approve_succeeds(@bulk_update_request, @admin)
        get bulk_update_request_path(@bulk_update_request)

        assert_response :success
        assert_select "tr", text: /Status\s+approved/
        assert_select "tr", text: /Approver\s+#{@admin.name}/
      end

      should "link to the forum topic when there is no forum post" do
        @bulk_update_request.update!(forum_post: nil)
        get bulk_update_request_path(@bulk_update_request)

        assert_response :success
        assert_select "tr", text: /Forum\s+#{@forum_topic.title}/ do
          assert_select "a[href=?]", forum_topic_path(@forum_topic)
        end
        assert_select "tr", text: /Votes/, count: 0
        assert_select ".forum-post-votes", count: 0
      end

      should "render when there is no forum topic" do
        @bulk_update_request.update!(forum_post: nil, forum_topic: nil)
        get bulk_update_request_path(@bulk_update_request)

        assert_response :success
        assert_select "tr", text: /Forum\s+None/
      end

      should "not allow viewing a BUR in a private topic for users who can't see the topic" do
        private_topic = create(:mod_up_forum_topic, title: "Secret mod topic")
        private_bur = as(@mod) { create(:bulk_update_request, user: @mod, forum_topic: private_topic, script: "create alias secret_a -> secret_b") }
        voter = create(:moderator_user, name: "secret_voter")
        create(:forum_post_vote, forum_post: private_bur.forum_post, creator: voter, score: 1)

        get bulk_update_request_path(private_bur)
        assert_response 403

        get_auth bulk_update_request_path(private_bur), @user
        assert_response 403

        get_auth bulk_update_request_path(private_bur), @mod
        assert_response :success
        assert_includes(response.body, "Secret mod topic")
        assert_includes(response.body, "secret_voter")
        assert_select ".forum-post-votes", count: 1
      end

      should "not allow viewing a BUR in a deleted topic for users who can't see deleted posts" do
        deleted_topic = create(:forum_topic, title: "Deleted topic title")
        deleted_bur = as(@mod) { create(:bulk_update_request, user: @mod, forum_topic: deleted_topic, script: "create alias del_a -> del_b") }
        voter = create(:moderator_user, name: "deleted_topic_voter")
        create(:forum_post_vote, forum_post: deleted_bur.forum_post, creator: voter, score: 1)
        deleted_topic.soft_delete!(updater: @mod)

        get bulk_update_request_path(deleted_bur)
        assert_response 403

        get_auth bulk_update_request_path(deleted_bur), @user
        assert_response 403

        get_auth bulk_update_request_path(deleted_bur), @mod
        assert_response :success
        assert_includes(response.body, "Deleted topic title")
        assert_includes(response.body, "deleted_topic_voter")
        assert_select ".forum-post-votes", count: 1
      end
    end

    context "#destroy" do
      context "for the creator" do
        should "reject the request" do
          delete_auth bulk_update_request_path(@bulk_update_request), @user
          assert_response :redirect
          assert_equal("rejected", @bulk_update_request.reload.status)
        end
      end

      context "for another Builder" do
        should "fail" do
          assert_difference("BulkUpdateRequest.count", 0) do
            delete_auth bulk_update_request_path(@bulk_update_request), create(:builder_user)
            assert_response 403
          end
        end
      end

      context "for an admin" do
        should "reject the request" do
          delete_auth bulk_update_request_path(@bulk_update_request), @admin
          assert_response :redirect
          assert_equal("rejected", @bulk_update_request.reload.status)
        end
      end

      context "for a moderator" do
        should "succeed for a BUR they can approve" do
          delete_auth bulk_update_request_path(@bulk_update_request), @mod
          assert_response :redirect
          assert_equal("rejected", @bulk_update_request.reload.status)
        end

        should "fail for a BUR that requires an admin" do
          create(:tag, name: "big_tag_a", post_count: 10_000)
          create(:tag, name: "big_tag_b", post_count: 10_000)
          @bulk_update_request.update!(script: "alias big_tag_a -> big_tag_b")

          delete_auth bulk_update_request_path(@bulk_update_request), @mod
          assert_response 403
          assert_equal("pending", @bulk_update_request.reload.status)
        end
      end

      context "for a builder who can approve the BUR" do
        should "fail" do
          create(:tag, name: "artist_a", category: Tag.categories.artist, post_count: 10)
          @bulk_update_request.update!(script: "alias artist_a -> artist_b")

          delete_auth bulk_update_request_path(@bulk_update_request), @builder
          assert_response 403
          assert_equal("pending", @bulk_update_request.reload.status)
        end
      end
    end

    context "#approve" do
      context "for a member" do
        should "fail" do
          assert_approve_fails(@bulk_update_request, @user)
        end
      end

      context "for a builder" do
        should "succeed for a small artist move" do
          create(:tag, name: "artist1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "artist1b", category: Tag.categories.general, post_count: 0)
          create(:tag, name: "artist2a", category: Tag.categories.artist, post_count: 20)

          bur = assert_approve_succeeds("rename artist1a -> artist1b\ncreate alias artist2a -> artist2b", @builder)
          assert_equal(true, TagAlias.exists?(antecedent_name: "artist2a", consequent_name: "artist2b", status: "active", forum_topic: bur.forum_topic))
        end

        should "fail when approving a BUR with a mix of allowed and disallowed lines" do
          create(:tag, name: "artist1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "artist1b", category: Tag.categories.general, post_count: 0)
          create(:tag, name: "artist1c", category: Tag.categories.artist, post_count: 101)
          create(:tag, name: "artist1d", category: Tag.categories.general, post_count: 300)

          assert_approve_fails("rename artist1a -> artist1b\ncreate alias artist1c -> artist1d", @builder)
          assert_equal(false, TagAlias.exists?(antecedent_name: "artist1c", consequent_name: "artist1d"))
        end

        should "fail if the script is changed to a disallowed script while approving the BUR" do
          create(:tag, name: "artist1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "artist1b", category: Tag.categories.general, post_count: 0)
          create(:tag, name: "artist1c", category: Tag.categories.artist, post_count: 101)
          create(:tag, name: "artist1d", category: Tag.categories.general, post_count: 300)
          @bulk_update_request = create(:bulk_update_request, script: "rename artist1a -> artist1b")

          stale_bur = BulkUpdateRequest.find(@bulk_update_request.id)
          @bulk_update_request.update!(script: "create alias artist1c -> artist1d")
          BulkUpdateRequest.stubs(:find).with(@bulk_update_request.id.to_s).returns(stale_bur)

          assert_approve_fails(@bulk_update_request, @builder)
          assert_equal(false, TagAlias.exists?(antecedent_name: "artist1c", consequent_name: "artist1d"))
        end

        should "fail when moving a non-artist tag" do
          create(:tag, name: "foo", post_count: 0)

          assert_approve_fails("alias foo -> bar", @builder)
          assert_equal(false, TagAlias.exists?(antecedent_name: "foo", consequent_name: "bar"))
        end

        should "fail when aliasing a small banned artist to a small artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 10)
          create(:artist, name: "art1a", is_banned: true)
          artist = create(:artist, name: "art1b")

          assert_approve_fails("alias art1a -> art1b", @builder, "Can't approve create alias [[art1a]] -> [[art1b]] ([[art1a]] is a banned artist; requires Admin)")
          assert_equal(false, artist.reload.is_banned?)
        end

        should "fail when aliasing a small artist to a small tag that isn't an artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)

          assert_approve_fails("alias art1a -> char1a", @builder)
          assert_equal(false, TagAlias.exists?(antecedent_name: "art1a", consequent_name: "char1a"))
        end

        should "fail when renaming a small banned artist to an unused name" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          artist = create(:artist, name: "art1a", is_banned: true)

          assert_approve_fails("rename art1a -> art1b", @builder, "Can't approve rename [[art1a]] -> [[art1b]] ([[art1a]] is a banned artist; requires Admin)")
          assert_equal("art1a", artist.reload.name)
        end

        should "fail when renaming a small artist to a banned artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 10)
          create(:artist, name: "art1a")
          artist = create(:artist, name: "art1b", is_banned: true, is_deleted: true)

          assert_approve_fails("rename art1a -> art1b", @builder, "Can't approve rename [[art1a]] -> [[art1b]] ([[art1b]] is a banned artist; requires Admin)")
          assert_equal(true, artist.reload.is_deleted?)
        end

        should "fail for a large artist move" do
          create(:tag, name: "artist1", category: Tag.categories.artist, post_count: 1000)

          assert_approve_fails("create alias artist1 -> artist2", @builder)
          assert_equal(false, TagAlias.exists?(antecedent_name: "artist1", consequent_name: "artist2"))
        end

        should "fail when deprecating a tag" do
          create(:tag, name: "small_tag", post_count: 10)
          create(:wiki_page, title: "small_tag", body: "asd")

          assert_approve_fails("deprecate small_tag", @builder)
          assert_equal(false, Tag.find_by(name: "small_tag").is_deprecated?)
        end

        should "fail when changing the category of a small tag" do
          create(:tag, name: "small_tag", post_count: 10)

          assert_approve_fails("category small_tag -> character", @builder)
          assert_equal(true, Tag.find_by(name: "small_tag").general?)
        end

        should "fail when changing the category of a tag that doesn't exist" do
          assert_approve_fails("category new_tag -> character", @builder)
          assert_equal(false, Tag.exists?(name: "new_tag"))
        end
      end

      context "for a mod" do
        should "succeed when approving small character implications" do
          create(:tag, name: "foo_(summer)", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "foo", category: Tag.categories.character, post_count: 200)
          create(:wiki_page, title: "foo_(summer)", body: "asd")
          create(:wiki_page, title: "foo", body: "asd")

          assert_approve_succeeds("imply foo_(summer) -> foo", @mod)
          assert_equal(true, TagImplication.exists?(antecedent_name: "foo_(summer)", consequent_name: "foo", status: "active"))
        end

        should "succeed when implying a small tag to a large tag" do
          create(:tag, name: "foo_(summer)", post_count: 10)
          create(:tag, name: "foo", post_count: 1000)
          create(:wiki_page, title: "foo_(summer)", body: "asd")
          create(:wiki_page, title: "foo", body: "asd")

          assert_approve_succeeds("imply foo_(summer) -> foo", @mod)
          assert_equal(true, TagImplication.exists?(antecedent_name: "foo_(summer)", consequent_name: "foo", status: "active"))
        end

        should "fail when implying a large tag to a large tag" do
          create(:tag, name: "foo_(summer)", category: Tag.categories.character, post_count: 201)
          create(:tag, name: "foo", category: Tag.categories.character, post_count: 1000)
          create(:wiki_page, title: "foo_(summer)", body: "asd")
          create(:wiki_page, title: "foo", body: "asd")

          assert_approve_fails("imply foo_(summer) -> foo", @mod)
          assert_equal(false, TagImplication.exists?(antecedent_name: "foo_(summer)", consequent_name: "foo", status: "active"))
        end

        should "succeed when aliasing two small non-artist tags" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 20)

          assert_approve_succeeds("alias char1a -> char1b", @mod)
          assert_equal(true, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "char1b", status: "active"))
        end

        should "succeed when adding an utility alias" do
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 20)

          assert_approve_succeeds("alias no_tag -> char1b", @mod)
          assert_equal(true, TagAlias.exists?(antecedent_name: "no_tag", consequent_name: "char1b", status: "active"))
        end

        should "succeed when aliasing a small tag to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)

          assert_approve_succeeds("alias char1a -> char1b", @mod)
          assert_equal(true, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "char1b", status: "active"))
        end

        should "fail when aliasing a large tag to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 201)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 300)

          assert_approve_fails("alias char1a -> char1b", @mod)
          assert_equal(false, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "char1b"))
        end

        should "fail when aliasing a small tag to a large tag that would change the large tag's category" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "gen1b", category: Tag.categories.general, post_count: 1000)

          assert_approve_fails("alias char1a -> gen1b", @mod)
          assert_equal(false, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "gen1b"))
        end

        should "fail when aliasing a small tag with implications to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)
          create(:tag_implication, antecedent_name: "char1a", consequent_name: "copyright1")

          assert_approve_fails("alias char1a -> char1b", @mod, "Can't approve create alias [[char1a]] -> [[char1b]] ([[char1a]] has implications; requires Admin)")
          assert_equal(false, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "char1b"))
        end

        should "fail when aliasing a small banned artist to a large artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 1000)
          create(:artist, name: "art1a", is_banned: true)
          artist = create(:artist, name: "art1b")

          assert_approve_fails("alias art1a -> art1b", @mod, "Can't approve create alias [[art1a]] -> [[art1b]] ([[art1a]] is a banned artist; requires Admin)")
          assert_equal(false, artist.reload.is_banned?)
        end

        should "fail when aliasing a small tag with a large cosplay tag to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)
          create(:tag, name: "char1a_(cosplay)", category: Tag.categories.character, post_count: 1000)

          assert_approve_fails("alias char1a -> char1b", @mod, "Can't approve create alias [[char1a]] -> [[char1b]] ([[char1a_(cosplay)]] is too large; requires Admin)")
          assert_equal(false, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "char1b"))
        end

        should "succeed when aliasing a small tag with a small cosplay tag to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)
          create(:tag, name: "char1a_(cosplay)", category: Tag.categories.character, post_count: 5)

          assert_approve_succeeds("alias char1a -> char1b", @mod)
          assert_equal(true, TagAlias.exists?(antecedent_name: "char1a", consequent_name: "char1b", status: "active"))
        end

        should "fail when aliasing a small artist with a large style tag to a large artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 1000)
          create(:tag, name: "art1a_(style)", category: Tag.categories.general, post_count: 1000)

          assert_approve_fails("alias art1a -> art1b", @mod, "Can't approve create alias [[art1a]] -> [[art1b]] ([[art1a_(style)]] is too large; requires Admin)")
          assert_equal(false, TagAlias.exists?(antecedent_name: "art1a", consequent_name: "art1b"))
        end

        should "fail when aliasing a small general tag with a large style tag to a large artist" do
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 1000)
          create(:tag, name: "gen1a_(style)", category: Tag.categories.general, post_count: 1000)

          assert_approve_fails("alias gen1a -> art1b", @mod, "Can't approve create alias [[gen1a]] -> [[art1b]] ([[gen1a_(style)]] is too large; requires Admin)")
        end

        should "fail when an earlier line changes the small tag's category before aliasing it to a large tag" do
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "gen1b", category: Tag.categories.general, post_count: 1000)

          assert_approve_fails("category gen1a -> character\nalias gen1a -> gen1b", @mod, "Can't approve create alias [[gen1a]] -> [[gen1b]] (requires Admin)")
          assert_equal(false, TagAlias.exists?(antecedent_name: "gen1a", consequent_name: "gen1b"))
          assert_equal(true, Tag.find_by_name("gen1b").general?)
        end

        should "fail when an earlier line adds an implication to the small tag before aliasing it to a large tag" do
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "gen1b", category: Tag.categories.general, post_count: 1000)
          create(:tag, name: "gen1c", category: Tag.categories.general, post_count: 5)
          create(:wiki_page, title: "gen1a")
          create(:wiki_page, title: "gen1c")

          assert_approve_fails("imply gen1a -> gen1c\nalias gen1a -> gen1b", @mod, "Can't approve create alias [[gen1a]] -> [[gen1b]] ([[gen1a]] has implications; requires Admin)")
          assert_equal(false, TagAlias.exists?(antecedent_name: "gen1a", consequent_name: "gen1b"))
          assert_equal(false, TagImplication.exists?(antecedent_name: "gen1b", consequent_name: "gen1c"))
        end

        should "succeed when an earlier line changes the small tag's category before aliasing it to a small tag" do
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "gen1b", category: Tag.categories.general, post_count: 20)

          assert_approve_succeeds("category gen1a -> character\nalias gen1a -> gen1b", @mod)
          assert_equal(true, TagAlias.exists?(antecedent_name: "gen1a", consequent_name: "gen1b", status: "active"))
        end

        should "succeed when renaming a small tag to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)

          assert_approve_succeeds("rename char1a -> char1b", @mod)
        end

        should "fail when renaming a small tag with implications to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)
          create(:tag_implication, antecedent_name: "char1a", consequent_name: "copyright1")

          assert_approve_fails("rename char1a -> char1b", @mod, "Can't approve rename [[char1a]] -> [[char1b]] ([[char1a]] has implications; requires Admin)")
          assert_equal(false, TagImplication.exists?(antecedent_name: "char1b", consequent_name: "copyright1"))
        end

        should "fail when renaming a small banned artist to a large artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 1000)
          create(:artist, name: "art1a", is_banned: true)
          artist = create(:artist, name: "art1b")

          assert_approve_fails("rename art1a -> art1b", @mod, "Can't approve rename [[art1a]] -> [[art1b]] ([[art1a]] is a banned artist; requires Admin)")
          assert_equal(false, artist.reload.is_banned?)
        end

        should "fail when renaming a small tag with a large cosplay tag to a large tag" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 10)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 1000)
          create(:tag, name: "char1a_(cosplay)", category: Tag.categories.character, post_count: 1000)

          assert_approve_fails("rename char1a -> char1b", @mod, "Can't approve rename [[char1a]] -> [[char1b]] ([[char1a_(cosplay)]] is too large; requires Admin)")
        end

        should "fail when renaming a small artist with a large style tag to a large artist" do
          create(:tag, name: "art1a", category: Tag.categories.artist, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 1000)
          create(:tag, name: "art1a_(style)", category: Tag.categories.general, post_count: 1000)

          assert_approve_fails("rename art1a -> art1b", @mod, "Can't approve rename [[art1a]] -> [[art1b]] ([[art1a_(style)]] is too large; requires Admin)")
        end

        should "fail when renaming a small general tag with a large style tag to a large artist" do
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "art1b", category: Tag.categories.artist, post_count: 1000)
          create(:tag, name: "gen1a_(style)", category: Tag.categories.general, post_count: 1000)

          assert_approve_fails("rename gen1a -> art1b", @mod, "Can't approve rename [[gen1a]] -> [[art1b]] ([[gen1a_(style)]] is too large; requires Admin)")
        end

        should "fail when an earlier line adds an implication to the small tag before renaming it to a large tag" do
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "gen1b", category: Tag.categories.general, post_count: 1000)
          create(:tag, name: "gen1c", category: Tag.categories.general, post_count: 5)
          create(:wiki_page, title: "gen1a")
          create(:wiki_page, title: "gen1c")

          assert_approve_fails("imply gen1a -> gen1c\nrename gen1a -> gen1b", @mod, "Can't approve rename [[gen1a]] -> [[gen1b]] ([[gen1a]] has implications; requires Admin)")
          assert_equal(false, TagImplication.exists?(antecedent_name: "gen1b", consequent_name: "gen1c"))
        end

        should "succeed when deprecating an empty tag" do
          create(:tag, name: "no_tag", post_count: 0)
          create(:wiki_page, title: "no_tag", body: "asd")

          assert_approve_succeeds("deprecate no_tag", @mod)
          assert_equal(true, Tag.find_by(name: "no_tag").is_deprecated?)
        end

        should "succeed when deprecating a small tag" do
          create(:tag, name: "small_tag", post_count: 10)
          create(:wiki_page, title: "small_tag", body: "asd")

          assert_approve_succeeds("deprecate small_tag", @mod)
          assert_equal(true, Tag.find_by(name: "small_tag").is_deprecated?)
        end

        should "fail when deprecating a tag that's too large" do
          create(:tag, name: "large_tag", post_count: 300)
          create(:wiki_page, title: "large_tag", body: "asd")

          assert_approve_fails("deprecate large_tag", @mod)
          assert_equal(false, Tag.find_by(name: "large_tag").is_deprecated?)
        end

        should "succeed when changing the category of a small tag" do
          create(:tag, name: "small_tag", post_count: 200)

          assert_approve_succeeds("category small_tag -> character", @mod)
          assert_equal(true, Tag.find_by(name: "small_tag").character?)
        end

        should "succeed when changing the category of a tag that doesn't exist" do
          assert_approve_succeeds("category new_tag -> character", @mod)
          assert_equal(true, Tag.find_by(name: "new_tag").character?)
        end

        should "fail when changing the category of a tag that's too large" do
          create(:tag, name: "large_tag", post_count: 201)

          assert_approve_fails("category large_tag -> character", @mod)
          assert_equal(true, Tag.find_by(name: "large_tag").general?)
        end

        should "succeed when removing a small artist alias" do
          create(:tag, name: "artist1", category: Tag.categories.artist, post_count: 0)
          create(:tag, name: "artist2", category: Tag.categories.artist, post_count: 20)
          create(:tag_alias, antecedent_name: "artist1", consequent_name: "artist2")

          assert_approve_succeeds("remove alias artist1 -> artist2", @mod)
          assert_equal(true, TagAlias.find_by(antecedent_name: "artist1", consequent_name: "artist2").deleted?)
        end

        should "fail when removing a large artist alias" do
          create(:tag, name: "artist1", category: Tag.categories.artist, post_count: 0)
          create(:tag, name: "artist2", category: Tag.categories.artist, post_count: 300)
          create(:tag_alias, antecedent_name: "artist1", consequent_name: "artist2")

          assert_approve_fails("remove alias artist1 -> artist2", @mod)
          assert_equal(false, TagAlias.find_by(antecedent_name: "artist1", consequent_name: "artist2").deleted?)
        end

        should "fail when removing a non-artist alias" do
          create(:tag, name: "char1a", category: Tag.categories.character, post_count: 0)
          create(:tag, name: "char1b", category: Tag.categories.character, post_count: 20)
          create(:tag_alias, antecedent_name: "char1a", consequent_name: "char1b")

          assert_approve_fails("remove alias char1a -> char1b", @mod)
          assert_equal(false, TagAlias.find_by(antecedent_name: "char1a", consequent_name: "char1b").deleted?)
        end
      end

      context "for an admin" do
        should "process and approve the request" do
          post_auth approve_bulk_update_request_path(@bulk_update_request), @admin

          assert_response :redirect
          assert_equal("processing", @bulk_update_request.reload.status)
          perform_enqueued_jobs
          assert_equal("approved", @bulk_update_request.reload.status)
        end

        should "fail if the BUR is approved by someone else at the same time" do
          stale_bur = BulkUpdateRequest.find(@bulk_update_request.id)
          @bulk_update_request.update!(status: "processing", approver: @mod)
          BulkUpdateRequest.stubs(:find).with(@bulk_update_request.id.to_s).returns(stale_bur)

          post_auth approve_bulk_update_request_path(@bulk_update_request), @admin

          assert_response 403
          assert_equal(@mod, @bulk_update_request.reload.approver)
        end

        should "return the error as JSON and leave the request pending when another request for the same tag is processing" do
          processing_bur = create(:bulk_update_request, script: "category aaa -> meta")
          bur = create(:bulk_update_request, script: "create alias aaa -> bbb")
          processing_bur.update!(status: "processing")
          post_auth approve_bulk_update_request_path(bur, format: :json), @admin

          assert_response 422
          assert_equal(["Can't approve this request while BUR ##{processing_bur.id} is still being processed"], response.parsed_body.dig("errors", "base"))
          assert_equal("pending", bur.reload.status)
          assert_nil(bur.approver)
        end

        should "update the posts from the approver's day when a mass update searches by date" do
          approver = create(:admin_user, time_zone: "Asia/Tokyo")
          # 2026-11-21 05:00 in Tokyo, 2026-11-20 in the site's time zone.
          post = create(:post, created_at: Time.utc(2026, 11, 20, 20, 0))
          # 2026-11-22 05:00 in Tokyo, 2026-11-21 in the site's time zone.
          other_post = create(:post, created_at: Time.utc(2026, 11, 21, 20, 0))
          bur = create(:bulk_update_request, script: "mass update date:2026-11-21 -> foo")

          post_auth approve_bulk_update_request_path(bur), approver
          Time.use_zone(Time.zone_default) { perform_enqueued_jobs } # Jobs run in a process that doesn't have the request's time zone.

          assert_equal("approved", bur.reload.status)
          assert_includes(post.reload.tag_array, "foo")
          assert_not_includes(other_post.reload.tag_array, "foo")
        end

        should "keep a converted pool's description in the wiki when a request that failed on a later line is approved again" do
          post = create(:post, tag_string: "aaa")
          favgroup = create(:favorite_group, creator: create(:gold_user), post_ids: [create(:post, tag_string: "zzz").id])
          as(@admin) { create(:pool, name: "cute_pool", description: "hello", post_ids: [post.id]) }
          bur = create(:bulk_update_request, script: "convert pool:cute_pool -> cute\nconvert favgroup:#{favgroup.id} -> ddd")

          # The last line fails the first time, because the favorite group is made private after the approval.
          post_auth approve_bulk_update_request_path(bur), @admin
          favgroup.update!(is_public: false)
          assert_raises(BulkUpdateRequest::Processor::Error) { perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob) }
          assert_equal("failed", bur.reload.status)

          favgroup.update!(is_public: true)
          post_auth approve_bulk_update_request_path(bur), @admin
          perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob)
          assert_equal("approved", bur.reload.status)
          assert_equal("hello", WikiPage.find_by_title("cute").body)
          assert_equal("aaa cute", post.reload.tag_string)
        end

        should "change nothing when a request that was already processed is processed again" do
          post = create(:post, tag_string: "aaa")
          create(:wiki_page, title: "aaa", body: "hello")
          create(:tag_implication, antecedent_name: "aaa", consequent_name: "ccc")
          bur = create(:bulk_update_request, script: "alias aaa -> bbb\nimply bbb -> ddd\ncategory eee -> meta")

          post_auth approve_bulk_update_request_path(bur), @admin
          perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob)
          assert_equal("approved", bur.reload.status)
          assert_equal("bbb ccc ddd", post.reload.tag_string)

          ProcessBulkUpdateRequestJob.perform_now(BulkUpdateRequest.find(bur.id))
          assert_equal("approved", bur.reload.status)
          assert_equal("bbb ccc ddd", post.reload.tag_string)
          assert_equal([%w[aaa bbb]], TagAlias.active.pluck(:antecedent_name, :consequent_name))
          assert_equal([%w[bbb ccc], %w[bbb ddd]], TagImplication.active.pluck(:antecedent_name, :consequent_name).sort)
          assert_equal([%w[bbb hello]], WikiPage.pluck(:title, :body))
          assert_equal("Meta", Tag.find_by_name("eee").category_name)
        end
      end
    end
  end
end
