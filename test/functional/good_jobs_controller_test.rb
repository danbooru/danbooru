require "test_helper"

class GoodJobsControllerTest < ActionDispatch::IntegrationTest
  context "The good job controller" do
    context "index action" do
      should "allow access for a superadmin" do
        get_auth good_job.jobs_path, create(:superadmin_user), reauthenticate: true

        assert_response :success
        assert_nil(CurrentUser.user)
      end

      should "redirect to the confirm password page if the superadmin hasn't recently reauthenticated" do
        get_auth good_job.jobs_path, create(:superadmin_user)

        assert_redirected_to Routes.confirm_password_session_path(url: "/good_job/jobs", locale: "en")
      end

      should "redirect a superadmin without 2FA to the 2FA setup page when 2FA is required" do
        Danbooru.config.stubs(:require_2fa_for_approvers?).returns(true)
        superadmin = create(:superadmin_user)

        get_auth good_job.jobs_path, superadmin, reauthenticate: true

        assert_redirected_to Routes.edit_user_totp_path(superadmin, locale: "en")
      end

      should "deny access for an admin" do
        get_auth good_job.jobs_path, create(:admin_user), reauthenticate: true

        assert_response 403
      end

      should "deny access for a member" do
        user = create(:user)
        Dmail.create_automated(to: user, title: "Test", body: "Test") # Test that the dmail notice renders

        get_auth good_job.jobs_path, user

        assert_response 403
        assert_nil(CurrentUser.user)
      end

      should "deny access for an anonymous user" do
        get good_job.jobs_path

        assert_response 403
      end

      should "return 400 for a JSON param name that isn't valid UTF-8" do
        # Filter params like in production. Otherwise the filter is only set once another test loads an encrypted model.
        filter = Rails.application.env_config["action_dispatch.parameter_filter"]
        Rails.application.env_config["action_dispatch.parameter_filter"] = [:password]

        post good_job.root_path, headers: { "Content-Type": "application/json", "X-Http-Method-Override": "GET" }, params: %({"\xFF": 1}).b

        assert_response 400
      ensure
        Rails.application.env_config["action_dispatch.parameter_filter"] = filter
      end

      should "clear the current user before the next request" do
        get_auth good_job.jobs_path, create(:superadmin_user), reauthenticate: true

        assert_response :success
        assert_nil(CurrentUser.user)

        get profile_path

        assert_response 404
        assert_nil(CurrentUser.user)
      end
    end

    context "pauses create action" do
      should "pause the queue for a superadmin" do
        post_auth good_job.pauses_path, create(:superadmin_user), reauthenticate: true, params: { type: "queue", value: "default" }

        assert_response 303
        assert_equal(true, GoodJob::Setting.paused?(queue: "default"))
      end

      should "not pause the queue if the superadmin hasn't recently reauthenticated" do
        post_auth good_job.pauses_path, create(:superadmin_user), params: { type: "queue", value: "default" }

        assert_redirected_to Routes.confirm_password_session_path(url: "/good_job/pauses", locale: "en")
        assert_equal(false, GoodJob::Setting.paused?(queue: "default"))
      end

      should "not pause the queue with a superadmin's API key" do
        superadmin = create(:superadmin_user)
        api_key = create(:api_key, user: superadmin, permitted_ip_addresses: ["1.2.3.4"])
        ActionDispatch::Request.any_instance.stubs(:remote_ip).returns("1.2.3.4")
        post good_job.pauses_path(login: superadmin.name, api_key: api_key.key), params: { type: "queue", value: "default" }, as: :json

        assert_redirected_to %r{\Ahttp://www\.example\.com/session/confirm_password\?}
        assert_equal(false, GoodJob::Setting.paused?(queue: "default"))
      end

      should "not pause the queue for an admin" do
        post_auth good_job.pauses_path, create(:admin_user), reauthenticate: true, params: { type: "queue", value: "default" }

        assert_response 403
        assert_equal(false, GoodJob::Setting.paused?(queue: "default"))
      end
    end
  end
end
