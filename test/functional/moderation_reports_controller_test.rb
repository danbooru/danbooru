require "test_helper"

class ModerationReportsControllerTest < ActionDispatch::IntegrationTest
  context "The moderation reports controller" do
    setup do
      @user = create(:user, created_at: 2.weeks.ago)
      @spammer = create(:user, created_at: 2.weeks.ago)
      @mod = create(:moderator_user, created_at: 2.weeks.ago)

      as(@spammer) do
        @dmail = create(:dmail, from: @spammer, owner: @user, to: @user)
        @comment = create(:comment, creator: @spammer)
        @forum_post = create(:forum_post, topic: build(:forum_topic), body: "xxx", creator: @spammer)
      end
    end

    context "new action" do
      should "render the access denied page for anonymous users" do
        get new_moderation_report_path
        assert_response 403
      end

      should "render" do
        get_auth new_moderation_report_path, @user, params: { moderation_report: { model_id: @comment.id, model_type: "Comment" }}

        assert_response :success
        assert_select "form input[name='moderation_report[reason]']"
        assert_select "form input[name='moderation_report[model_id]'][value='#{@comment.id}']"
        assert_select "form input[name='moderation_report[model_type]'][value=Comment]"
      end

      should "not raise an exception when given an invalid model" do
        @user = create(:user)
        get_auth new_moderation_report_path(moderation_report: { model_type: "User", model_id: @user.id }), @user
        assert_response 403
      end

      should "return 403 for a message that doesn't exist" do
        get_auth new_moderation_report_path(moderation_report: { model_type: "Comment", model_id: 0 }), @user
        assert_response 403

        get_auth new_moderation_report_path(moderation_report: { model_type: "Comment" }), @user
        assert_response 403
      end
    end

    context "index action" do
      setup do
        @comment_report = create(:moderation_report, model: @comment, creator: @user)
        @forum_report = create(:moderation_report, model: @forum_post, creator: @user)
        @dmail_report = create(:moderation_report, reason: "spam", model: @dmail, creator: build(:builder_user, created_at: 2.weeks.ago))
      end

      should "render the access denied page for anonymous users" do
        get moderation_reports_path
        assert_response 403
      end

      context "as a user" do
        should "show reports submitted by the current user" do
          get_auth moderation_reports_path, @user

          assert_response :success
          assert_select "tbody tr", count: 2
          assert_select "tr#moderation-report-#{@comment_report.id}", count: 1
          assert_select "tr#moderation-report-#{@forum_report.id}", count: 1
          assert_select "tr#moderation-report-#{@dmail_report.id}", count: 0
        end

        should "not return more than 200 reports per page in HTML, or 1000 in the API" do
          ModerationReport.insert_all!(Array.new(200) { @comment_report.attributes.except("id") }) # rubocop:disable Rails/SkipsModelValidations

          get_auth moderation_reports_path(limit: 1000), @user, as: :json
          assert_response :success
          assert_operator(response.parsed_body.size, :>, 200)

          get_auth moderation_reports_path(limit: 1000), @user
          assert_response :success
          assert_select "tbody tr", count: 200
        end

        should "not show reports submitted by other users" do
          get_auth moderation_reports_path, create(:user)

          assert_response :success
          assert_select "tbody tr", count: 0
        end
      end

      context "as a moderator" do
        should "show all reports" do
          get_auth moderation_reports_path, @mod

          assert_response :success
          assert_select "tbody tr", count: ModerationReport.count
        end

        should "show the links for handling reports to moderators" do
          get_auth moderation_reports_path, @mod

          assert_response :success
          assert_select "#moderation-report-#{@comment_report.id} a", text: "Mark as handled", count: 1
          assert_select "#moderation-report-#{@comment_report.id} a", text: "Reject", count: 1
        end

        modreports = respond_to_search.as_user { @mod }
        should modreports.with { [@dmail_report, @forum_report, @comment_report] }
        should modreports.search_params(reason_matches: "spam").with { @dmail_report }
        should modreports.search_params(recipient_id: -> { @spammer.id }).with { [@dmail_report, @forum_report, @comment_report] }
        should modreports.search_params(recipient_name: -> { @spammer.name }).with { [@dmail_report, @forum_report, @comment_report] }

        should modreports.search_params(model_id: -> { @comment.id }, model_type: "Comment").with { @comment_report }
        should modreports.search_params(model_type: "ForumPost").with { @forum_report }
        should modreports.search_params(ForumPost: { body_matches: "xxx" }).with { @forum_report }
        should modreports.search_params(creator_name: -> { @dmail_report.creator.name }).with { @dmail_report }

        should "include the reported dmail" do
          get_auth moderation_reports_path(search: { id: @dmail_report.id }, only: "id,model[body]"), @mod, as: :json

          assert_response :success
          assert_equal(@dmail.body, response.parsed_body.sole.dig("model", "body"))
        end

        should "show the sender of a dmail as the reported user" do
          get_auth moderation_reports_path(search: { id: @dmail_report.id }), @mod

          assert_response :success
          assert_select "a[href=?]", moderation_reports_path(search: { recipient_name: @spammer.name }), count: 1
        end

        should "not show the reported dmail's share key" do
          get_auth moderation_reports_path, @mod

          assert_response :success
          assert_select "a[href='#{dmail_path(@dmail)}']"
          assert_no_match(@dmail.key, response.body)
        end

        should "not include the reported dmail's share key in the API" do
          get_auth moderation_reports_path(search: { id: @dmail_report.id }, only: "id,model"), @mod, as: :json

          assert_response :success
          assert_equal(@dmail.id, response.parsed_body.sole.dig("model", "id"))
          assert_equal(false, response.parsed_body.sole["model"].key?("key"))
        end

        should "find reported dmails by their sender, not by the user who received them" do
          sender = create(:user, created_at: 2.weeks.ago)
          recipient = create(:user, created_at: 2.weeks.ago)
          report = create(:moderation_report, model: create(:dmail, owner: recipient, from: sender, to: recipient), creator: recipient)

          get_auth moderation_reports_path(search: { recipient_name: sender.name }), @mod, as: :json
          assert_response :success
          assert_equal([report.id], response.parsed_body.pluck("id"))

          get_auth moderation_reports_path(search: { recipient_name: recipient.name }), @mod, as: :json
          assert_response :success
          assert_equal([], response.parsed_body.pluck("id"))
        end

        should "return an error for an array or hash in recipient_id" do
          get_auth moderation_reports_path(format: :json, search: { recipient_id: [@spammer.id] }), @mod
          assert_response 422

          get_auth moderation_reports_path(format: :json, search: { recipient_id: { x: @spammer.id }}), @mod
          assert_response 422
        end

        should "return no reports when searching for two kinds of reported content at once" do
          get_auth moderation_reports_path(search: { Comment: { id: @comment.id }}, format: :json), @mod
          assert_equal([@comment_report.id], response.parsed_body.pluck("id"))

          get_auth moderation_reports_path(search: { Comment: { id: @comment.id }, Dmail: { id: @dmail.id }}, format: :json), @mod
          assert_response :success
          assert_equal([], response.parsed_body)

          get_auth moderation_reports_path(search: { Comment: { id: @comment.id }, model_type: "Dmail" }, format: :json), @mod
          assert_response :success
          assert_equal([], response.parsed_body)
        end
      end
    end

    context "show action" do
      should "redirect" do
        @report = create(:moderation_report, model: @comment, creator: @user)
        get_auth moderation_report_path(@report), @mod
        assert_redirected_to moderation_reports_path(search: { id: @report.id })
      end

      should "redirect logged-in users to the index page, but not anonymous users" do
        report = create(:moderation_report, model: @comment, creator: @user)

        get moderation_report_path(report)
        assert_response 403

        get_auth moderation_report_path(report), @user
        assert_redirected_to moderation_reports_path(search: { id: report.id })
      end
    end

    context "create action" do
      should "return 403 for a model_type that can't be reported" do
        post_auth moderation_reports_path, @user, params: { moderation_report: { model_id: @user.id, model_type: "User", reason: "xxx" }}
        assert_response 403

        post_auth moderation_reports_path, @user, params: { moderation_report: { model_id: @user.id, model_type: "foo", reason: "xxx" }}
        assert_response 403
      end

      should "return 403 for a message that doesn't exist" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @user, params: { moderation_report: { model_type: "Comment", model_id: 0, reason: "spam" }}
          assert_response 403

          post_auth moderation_reports_path(format: :js), @user, params: { moderation_report: { model_type: "Dmail", model_id: 0, reason: "spam" }}, xhr: true
          assert_response 403

          post_auth moderation_reports_path(format: :json), @user, params: { moderation_report: { model_type: "ForumPost", model_id: "", reason: "spam" }}
          assert_response 403
        end
      end

      should "return 403 for a message ID that isn't a whole number" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @user, params: { moderation_report: { model_type: "Comment", model_id: "#{@comment.id}abc", reason: "spam" }}
        end

        assert_response 403
      end

      should "create a new moderation report on a comment" do
        assert_difference("ModerationReport.count", 1) do
          post_auth moderation_reports_path, @user, params: { format: "js", moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}
          assert_response :success
          assert_js_notice(:info, "Report submitted")
        end
      end

      should "create a new moderation report on a forum post" do
        assert_difference("ModerationReport.count", 1) do
          post_auth moderation_reports_path, @user, params: { format: "js", moderation_report: { model_id: @forum_post.id, model_type: "ForumPost", reason: "xxx" }}
          assert_response :success
        end
      end

      should "create a new moderation report on a dmail" do
        assert_difference("ModerationReport.count", 1) do
          post_auth moderation_reports_path, @user, params: { format: "js", moderation_report: { model_id: @dmail.id, model_type: "Dmail", reason: "xxx" }}
          assert_response :success
        end
      end

      should "show an error when the reason is too long" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path(format: "js"), @user, params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "x" * 141 }}
        end

        assert_js_notice(:error, "Reason is too long (maximum is 140 characters)")
      end

      should "not allow reporting the same message twice" do
        create(:moderation_report, model: @comment, creator: @user)

        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @user, params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}, as: :json
        end

        assert_response 422
        assert_equal(["have already reported this message."], response.parsed_body.dig("errors", "creator"))
      end

      should "not allow users to report their own comments" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @spammer, params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}
          assert_response 403
        end
      end

      should "not allow users to report their own forum posts" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @spammer, params: { moderation_report: { model_id: @forum_post.id, model_type: "ForumPost", reason: "xxx" }}
          assert_response 403
        end
      end

      should "not allow reporting a moderator's comment" do
        @comment = create(:comment, creator: @mod)

        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @user, params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}
          assert_response 403
        end
      end

      should "not allow reporting a deleted comment" do
        @comment = create(:comment, creator: @spammer, is_deleted: true)

        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, @user, params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}
          assert_response 403
        end
      end

      should "not allow reporting a dmail sent to someone else" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, create(:user), params: { moderation_report: { model_id: @dmail.id, model_type: "Dmail", reason: "xxx" }}
          assert_response 403
        end
      end

      should "not allow banned users to create reports" do
        assert_no_difference("ModerationReport.count") do
          post_auth moderation_reports_path, create(:banned_user), params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}
          assert_response 403
        end
      end

      should "not allow anonymous users to create reports" do
        assert_no_difference("ModerationReport.count") do
          post moderation_reports_path, params: { moderation_report: { model_id: @comment.id, model_type: "Comment", reason: "xxx" }}
          assert_response 403
        end
      end
    end

    context "update action" do
      should "not allow non-mods to update moderation reports" do
        report = create(:moderation_report, model: @comment, creator: @user)
        put_auth moderation_report_path(report), @user, params: { moderation_report: { status: "handled" }}, xhr: true

        assert_response 403
      end

      should "allow a moderator to mark a moderation report as handled" do
        report = create(:moderation_report, model: @comment, creator: @user)
        put_auth moderation_report_path(report), @mod, params: { moderation_report: { status: "handled" }}, xhr: true

        assert_response :success
        assert_equal("handled", report.reload.status)
        assert_equal(true, @user.dmails.received.exists?(from: User.system, title: "Thank you for reporting comment ##{@comment.id}"))
        assert_equal(true, ModAction.moderation_report_handled.exists?(creator: @mod))
        assert_equal(report, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end

      should "not notify the reporter twice when two moderators handle a report at the same time" do
        report = create(:moderation_report, model: @comment, creator: @user)
        stale_report = ModerationReport.find(report.id)
        report.update!(status: :handled, updater: @mod)
        ModerationReport.stubs(:find).with(report.id.to_s).returns(stale_report)

        assert_no_difference("Dmail.count") do
          put_auth moderation_report_path(report), create(:moderator_user), params: { moderation_report: { status: "handled" }}, as: :json
        end
      end

      should "return an error for an unknown status" do
        report = create(:moderation_report, model: @comment, creator: @user)
        put_auth moderation_report_path(report), @mod, params: { moderation_report: { status: "bogus" }}, as: :json

        assert_response 422
        assert_equal("pending", report.reload.status)
      end

      should "return an error for a status that's a decimal number" do
        report = create(:moderation_report, model: @comment, creator: @user)
        put_auth moderation_report_path(report, format: :json), @mod, params: { moderation_report: { status: "1.9" }}

        assert_response 422
        assert_equal("pending", report.reload.status)
      end

      should "allow a moderator to mark a moderation report as rejected" do
        report = create(:moderation_report, model: @comment, creator: @user)
        put_auth moderation_report_path(report), @mod, params: { moderation_report: { status: "rejected" }}, xhr: true

        assert_response :success
        assert_equal("rejected", report.reload.status)
        assert_equal(false, @user.dmails.received.exists?(from: User.system))
        assert_equal(true, ModAction.moderation_report_rejected.exists?(creator: @mod))
        assert_equal(report, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end
    end
  end
end
