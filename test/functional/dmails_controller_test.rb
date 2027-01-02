require "test_helper"

class DmailsControllerTest < ActionDispatch::IntegrationTest
  context "The dmails controller" do
    setup do
      @user = create(:member_user, unread_dmail_count: 1)
      @unrelated_user = create(:moderator_user)
      @dmail = create(:dmail, owner: @user, from: @user)
      @system_dmail = create(:dmail, owner: @user, from: User.system)
    end

    context "new action" do
      should "render the form" do
        get_auth new_dmail_path, @user

        assert_response :success
        assert_select "input[name='dmail[to_name]']"
        assert_select "input[name='dmail[title]']"
      end

      should "render for json" do
        get_auth new_dmail_path(dmail: { title: "hi" }, format: :json), @user

        assert_response :success
        assert_equal("hi", response.parsed_body["title"])
      end

      context "with a respond_to_id" do
        should "not allow users to quote dmails belonging to unrelated users " do
          get_auth new_dmail_path, @unrelated_user, params: { respond_to_id: @dmail.id }
          assert_response 403
        end

        should "prefill the fields" do
          get_auth new_dmail_path, @user, params: { respond_to_id: @dmail.id }

          assert_response :success
          assert_select "#dmail_to_name[value='#{@dmail.to.name}']"
          assert_select "#dmail_title[value='Re: #{@dmail.title}']"
          assert_select "#dmail_body", text: %r{\[quote\]\s+#{@user.pretty_name} said:\s+#{@dmail.body}\s+\[/quote\]}
        end

        should "return the recipient for replies, but not for forwarded messages, in the API" do
          dmail = create(:dmail, owner: @user, to: @user, from: @unrelated_user)

          get_auth new_dmail_path(respond_to_id: dmail.id, format: :json), @user
          assert_equal(@unrelated_user.id, response.parsed_body["to_id"])

          get_auth new_dmail_path(respond_to_id: dmail.id, forward: "true", format: :json), @user
          assert_nil(response.parsed_body["to_id"])
        end

        context "and a forward flag" do
          should "not populate the to field" do
            get_auth new_dmail_path, @user, params: { respond_to_id: @dmail.id, forward: true }

            assert_response :success
            assert_select "#dmail_to_name:not([value])"
            assert_select "#dmail_body", text: /#{@dmail.body}/
          end
        end
      end

      should "return 400 for a respond_to_id param that is an array or hash" do
        get_auth new_dmail_path(respond_to_id: [@dmail.id]), @user
        assert_response 400

        get_auth new_dmail_path(respond_to_id: { a: @dmail.id }), @user
        assert_response 400
      end
    end

    context "index action" do
      setup do
        @received_dmail = create(:dmail, owner: @user, body: "blah", to: @user, from: @unrelated_user, is_read: true)
        @deleted_dmail = create(:dmail, owner: @user, title: "UMAD", to: @unrelated_user, from: @user, is_deleted: true)
        @unrelated_dmail = create(:dmail, owner: @unrelated_user, from: @unrelated_user)
      end

      should "not be visible to anonymous users" do
        get dmails_path
        assert_response 403
      end

      should "render" do
        get_auth dmails_path, @user
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])
      end

      should "show the folder's name and let users report the dmails they received" do
        dmail = create(:dmail, owner: @user, to: @user, from: create(:user))
        get_auth dmails_path(search: { folder: "received" }), @user

        assert_response :success
        assert_select "h1", text: "Received Messages"
        assert_select "#dmail-#{dmail.id} a[href='#{new_moderation_report_path(moderation_report: { model_type: "Dmail", model_id: dmail.id })}']", text: "Report"
        assert_select "#dmail-#{@received_dmail.id} a", text: "Report", count: 0
      end

      should "keep the search terms in the search form" do
        get_auth dmails_path(search: { title_matches: "UMAD", message_matches: "blah" }), @user

        assert_select "input[name='search[title_matches]'][value='UMAD']"
        assert_select "input[name='search[message_matches]'][value='blah']"
      end

      should "return 422 for a message_matches param that isn't a string" do
        get_auth dmails_path, @user, params: { search: { message_matches: ["a", "b"] }}, as: :json
        assert_response 422
        assert_equal("message_matches must be a string", response.parsed_body["message"])

        get_auth dmails_path, @user, params: { search: { message_matches: { a: "b" }}}, as: :json
        assert_response 422
      end

      should "return 422 for a folder param that isn't a string" do
        get_auth dmails_path(search: { folder: ["sent"] }), @user
        assert_response 422

        get_auth dmails_path(search: { folder: { a: "b" }}), @user
        assert_response 422
      end

      should "work for a folder param that is a number" do
        post_auth dmails_path, @user, params: { search: { folder: 5 }}, headers: { "X-Http-Method-Override": "GET", "Accept": "text/html" }, as: :json
        assert_response :success
      end

      should "not list reported dmails owned by other users to moderators" do
        create(:moderation_report, model: @received_dmail, creator: @user)

        get_auth dmails_path(search: { folder: "all" }), @unrelated_user, as: :json
        assert_response :success
        assert_not_includes(response.parsed_body.pluck("id"), @received_dmail.id)
      end

      search = respond_to_search.as_user { @user }
      should search.with { [@deleted_dmail, @received_dmail, @system_dmail, @dmail] }
      should search.search_params(folder: "sent").with { @dmail }
      should search.search_params(folder: "received").with { @received_dmail }
      should search.search_params(title_matches: "UMAD").with { @deleted_dmail }
      should search.search_params(message_matches: "blah").with { @received_dmail }
      should search.search_params(is_read: "true").with { @received_dmail }
      should search.search_params(is_deleted: "true").with { @deleted_dmail }
      should search.search_params(folder: "deleted").with { @deleted_dmail }
      should search.search_params(folder: "all").with { [@deleted_dmail, @received_dmail, @system_dmail, @dmail] }
      should search.search_params(folder: "foo").with { [] }
      should search.search_params(folder: "Received").with { @received_dmail }

      should "list only unread dmails in the unread folder" do
        unread_dmail = create(:dmail, owner: @user, to: @user, from: @unrelated_user)
        create(:dmail, owner: @user, to: @user, from: @unrelated_user, is_deleted: true)

        get_auth dmails_path(search: { folder: "unread" }), @user, as: :json
        assert_equal([unread_dmail.id], response.parsed_body.pluck("id"))
      end

      context "using includes" do
        should search.search_params(to_id: -> { @unrelated_user.id }).with { @deleted_dmail }
        should search.search_params(from_id: -> { @user.id }).with { [@deleted_dmail, @dmail] }

        should search.search_params(from_name: -> { @unrelated_user.name }).with { @received_dmail }
        should search.search_params(from: { level: User::Levels::MODERATOR }).with { [@received_dmail, @system_dmail] }
      end

      context "as a banned user" do
        setup do
          @banned_user = create(:banned_user)
          @dmail = create(:dmail, owner: @banned_user)
        end

        should respond_to_search.as_user { @banned_user }.with { @dmail }
      end
    end

    context "show action" do
      should "return 400 for a key param that is an array or hash" do
        get_auth dmail_path(@dmail, key: ["x"]), @dmail.owner
        assert_response 400

        get_auth dmail_path(@dmail, key: { a: "x" }), @unrelated_user
        assert_response 400
      end

      should "show dmails owned by the current user" do
        get_auth dmail_path(@dmail), @dmail.owner
        assert_response :success
        assert_equal("no-store", response.headers["Cache-Control"])

        assert_select "#dmail-respond", count: 1, text: "Respond"
        assert_select "#dmail-forward", count: 1, text: "Forward"
        assert_select "#dmail-share", count: 1, text: "Share"
      end

      should "copy the share link to the clipboard" do
        get_auth dmail_path(@dmail), @dmail.owner
        assert_response :success

        share_url = dmail_url(@dmail, key: @dmail.key)
        assert_select "[x-data] #dmail-share[href=?]", share_url
      end

      should "not show dmails not owned by the current user" do
        get_auth dmail_path(@dmail), @unrelated_user
        assert_response(403)
      end

      should "show dmails not owned by the current user when given a valid key" do
        get_auth dmail_path(@dmail, key: @dmail.key), @unrelated_user

        assert_response :success
        assert_select ".prose", text: @dmail.body
      end

      should "not show dmails not owned by the current user when given an invalid key" do
        get_auth dmail_path(@dmail, key: "#{@dmail.key}blah"), @unrelated_user
        assert_response 403
      end

      should "show reported dmails to moderators" do
        create(:moderation_report, model: @dmail, creator: @user)

        get_auth dmail_path(@dmail), @unrelated_user
        assert_response :success

        get_auth dmail_path(@dmail), create(:user)
        assert_response 403
      end

      should "include the share key in the api for the owner" do
        get_auth dmail_path(@dmail), @user, as: :json

        assert_response :success
        assert_equal(@dmail.key, response.parsed_body["key"])
      end

      should "not include the share key in the api for moderators viewing reported dmails" do
        create(:moderation_report, model: @dmail, creator: @user)
        get_auth dmail_path(@dmail), @unrelated_user, as: :json

        assert_response :success
        assert_equal(@dmail.id, response.parsed_body["id"])
        assert_not(response.parsed_body.key?("key"))
      end

      should "not include the share key in the api for other users viewing a dmail with a key" do
        get_auth dmail_path(@dmail, key: @dmail.key), @unrelated_user, as: :json

        assert_response :success
        assert_not(response.parsed_body.key?("key"))
      end

      should "not show dmails to superadmins" do
        get_auth dmail_path(@dmail), create(:superadmin_user)
        assert_response 403
      end

      should "not show reply/report buttons for system dmails" do
        get_auth dmail_path(@system_dmail), @dmail.owner
        assert_response :success

        assert_select "#dmail-respond", count: 0
        assert_select "#dmail-report", count: 0
      end

      should "mark dmails as read" do
        assert_equal(false, @dmail.is_read)
        get_auth dmail_path(@dmail), @dmail.owner

        assert_response :success
        assert_equal(true, @dmail.reload.is_read)
      end

      should "not mark dmails as read in the api" do
        assert_equal(false, @dmail.is_read)
        get_auth dmail_path(@dmail, format: :json), @dmail.owner

        assert_response :success
        assert_equal(false, @dmail.reload.is_read)
      end

      should "not mark dmails as read when viewing dmails owned by another user" do
        assert_equal(false, @dmail.is_read)
        get_auth dmail_path(@dmail, key: @dmail.key), @unrelated_user

        assert_response :success
        assert_equal(false, @dmail.reload.is_read)
      end
    end

    context "create action" do
      should "return an error for a recipient ID that isn't a whole number" do
        user = create(:user)

        assert_no_difference("Dmail.count") do
          post_auth dmails_path, @user, params: { dmail: { to_id: "#{user.id}abc", title: "test", body: "test" }}, as: :json
        end

        assert_response 422
      end

      should "return an error for a missing title and body" do
        assert_no_difference("Dmail.count") do
          post_auth dmails_path, @user, params: { dmail: { to_id: create(:user).id }}, as: :json
        end

        assert_response 422
      end

      should "return an error and not send the dmail when the recipient is missing" do
        post_auth dmails_path(format: :json), @user, params: { dmail: { to_id: nil, title: "foo", body: "bar" }}, as: :json
        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "to"))

        post_auth dmails_path(format: :json), @user, params: { dmail: { to_name: nil, title: "foo", body: "bar" }}, as: :json
        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "to"))

        post_auth dmails_path(format: :json), @user, params: { dmail: { title: "foo", body: "bar" }}, as: :json
        assert_response 422
        assert_equal(["must exist"], response.parsed_body.dig("errors", "to"))

        assert_equal(0, Dmail.where(title: "foo").count)
      end

      setup do
        @user2 = create(:user)
      end

      should "create two messages, one for the sender and one for the recipient" do
        assert_difference("Dmail.count", 2) do
          dmail_attribs = { to_id: @user2.id, title: "abc", body: "abc" }
          post_auth dmails_path, @user, params: { dmail: dmail_attribs }
          assert_redirected_to dmail_path(Dmail.last)
        end
      end

      should "send an email if the recipient has email notifications turned on" do
        recipient = create(:user, receive_email_notifications: true, email_address: build(:email_address))
        post_auth dmails_path, @user, params: { dmail: { to_name: recipient.name, title: "test", body: "test" }}

        assert_redirected_to Dmail.last
        assert_enqueued_emails 1

        perform_enqueued_jobs
        assert_performed_jobs(1, only: MailDeliveryJob)
      end

      should "not send an email if the recipient has email notifications turned off" do
        recipient = create(:user, receive_email_notifications: false, email_address: build(:email_address))
        post_auth dmails_path, @user, params: { dmail: { to_name: recipient.name, title: "test", body: "test" }}

        assert_equal(1, recipient.dmails.received.count)
        assert_enqueued_emails 0
      end

      should "not allow banned users to send dmails" do
        create(:ban, user: @user)
        @user.reload

        assert_difference("Dmail.count", 0) do
          post_auth dmails_path, @user, params: { dmail: { to_id: @unrelated_user.id, title: "abc", body: "abc" }}
          assert_response 403
        end
      end

      should "rate limit dmails by level and experience" do
        post_auth dmails_path, create(:builder_user), params: { dmail: { to_id: @user2.id, title: "abc", body: "abc" }}
        assert_rate_limit("dmails:create", per_minute: 4, burst: 60)

        post_auth dmails_path, @user, params: { dmail: { to_id: @user2.id, title: "abc", body: "abc" }}
        assert_rate_limit("dmails:create", per_minute: 0.5, burst: 5)

        travel(25.hours)
        post_auth dmails_path, @user, params: { dmail: { to_id: @user2.id, title: "abc", body: "abc" }}
        assert_rate_limit("dmails:create", per_minute: 1, burst: 5)
      end
    end

    context "update action" do
      should "allow deletion if the dmail is owned by the current user" do
        put_auth dmail_path(@dmail), @user, params: { dmail: { is_deleted: true }}

        assert_redirected_to dmail_path(@dmail)
        assert_equal(true, @dmail.reload.is_deleted)
      end

      should "not allow deletion if the dmail is not owned by the current user" do
        put_auth dmail_path(@dmail), @unrelated_user, params: { dmail: { is_deleted: true }}

        assert_response 403
        assert_equal(false, @dmail.reload.is_deleted)
      end

      should "not allow updating if the dmail is not owned by the current user even with a dmail key" do
        put_auth dmail_path(@dmail), @unrelated_user, params: { dmail: { is_deleted: true }, key: @dmail.key }

        assert_response 403
        assert_equal(false, @dmail.reload.is_deleted)
      end

      should "update user's unread_dmail_count when marking dmails as read or unread" do
        put_auth dmail_path(@dmail), @user, params: { dmail: { is_read: true }}
        assert_equal(true, @dmail.reload.is_read)
        assert_equal(1, @user.reload.unread_dmail_count)

        put_auth dmail_path(@dmail), @user, params: { dmail: { is_read: false }}
        assert_equal(false, @dmail.reload.is_read)
        assert_equal(2, @user.reload.unread_dmail_count)
      end

      should "update the unread dmail count when an unread dmail is deleted and undeleted" do
        user = create(:user)
        dmail = create(:dmail, owner: user, to: user)
        assert_equal(1, user.reload.unread_dmail_count)

        put_auth dmail_path(dmail, format: :js), user, params: { dmail: { is_deleted: true }}
        assert_response :success
        assert_equal(0, user.reload.unread_dmail_count)

        put_auth dmail_path(dmail, format: :js), user, params: { dmail: { is_deleted: false }}
        assert_response :success
        assert_equal(1, user.reload.unread_dmail_count)
      end
    end

    context "mark all as read action" do
      setup do
        @sender = create(:user)
        @recipient = create(:user)

        @dmail1 = create(:dmail, from: @sender, owner: @recipient, to: @recipient)
        @dmail2 = create(:dmail, from: @sender, owner: @recipient, to: @recipient)
        @dmail3 = create(:dmail, from: @sender, owner: @recipient, to: @recipient, is_read: true)
        @dmail4 = create(:dmail, from: @sender, owner: @recipient, to: @recipient, is_deleted: true)
      end

      should "mark all unread, undeleted dmails as read" do
        assert_equal(4, @recipient.dmails.count)
        assert_equal(2, @recipient.dmails.active.unread.count)
        assert_equal(2, @recipient.reload.unread_dmail_count)
        post_auth mark_all_as_read_dmails_path(format: :js), @recipient

        assert_response :success
        assert_equal(0, @recipient.reload.unread_dmail_count)
        assert_equal(true, [@dmail1, @dmail2, @dmail3, @dmail4].map(&:reload).all?(&:is_read))
      end

      should "not mark any dmails as read if updating the unread dmail count fails" do
        login_as(@recipient)
        User.any_instance.stubs(:with_lock).raises(ActiveRecord::Deadlocked)
        post mark_all_as_read_dmails_path(format: :js)

        assert_response 500
        assert_equal(2, @recipient.dmails.active.unread.count)
        assert_equal(2, @recipient.reload.unread_dmail_count)

        User.any_instance.unstub(:with_lock)
        post mark_all_as_read_dmails_path(format: :js)

        assert_response :success
        assert_equal(0, @recipient.dmails.active.unread.count)
        assert_equal(0, @recipient.reload.unread_dmail_count)
      end

      should "work for a JSON request" do
        post_auth mark_all_as_read_dmails_path(format: :json), @recipient

        assert_response :success
        assert_equal(0, @recipient.reload.unread_dmail_count)
      end
    end

    context "when a user has unread dmails" do
      should "show the unread dmail notice" do
        get_auth posts_path, @user

        assert_response :success
        assert_select "#dmail-notice", 1
        assert_select "#nav-my-account", text: "My Account (2)"
      end

      should "not show the unread dmail notice after closing it" do
        cookies[:hide_dmail_notice] = @user.dmails.active.unread.first.id
        get_auth posts_path, @user

        assert_response :success
        assert_select "#dmail-notice", 0
        assert_select "#nav-my-account", text: "My Account (2)"
      end

      should "come back when a new dmail arrives after closing it" do
        user = create(:user)
        old_dmail = create(:dmail, owner: user, to: user)
        cookies[:hide_dmail_notice] = old_dmail.id
        get_auth posts_path, user
        assert_select "#dmail-notice", count: 0

        new_dmail = create(:dmail, owner: user, to: user)
        get_auth posts_path, user
        assert_select "#dmail-notice[data-id='#{new_dmail.id}']", count: 1
      end
    end
  end
end
