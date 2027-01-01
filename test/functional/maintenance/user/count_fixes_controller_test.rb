require "test_helper"

module Maintenance
  module User
    class CountFixesControllerTest < ActionDispatch::IntegrationTest
      context "The count fixes controller" do
        setup do
          @user = create(:user)
        end

        context "new action" do
          should "render" do
            get_auth new_maintenance_user_count_fixes_path, @user

            assert_response :success
            assert_select "form[action='#{maintenance_user_count_fixes_path}'] input[value=Continue]"
          end

          should "not allow anonymous users" do
            get new_maintenance_user_count_fixes_path
            assert_response 403
          end
        end

        context "create action" do
          should "correct the user's counts" do
            create(:post, uploader: @user)
            @user.update_columns(post_upload_count: 42, post_update_count: 42, note_update_count: 42) # rubocop:disable Rails/SkipsModelValidations

            post_auth maintenance_user_count_fixes_path, @user

            assert_redirected_to profile_path
            assert_equal(1, @user.reload.post_upload_count)
            assert_equal(@user.post_versions.count, @user.post_update_count)
            assert_equal(0, @user.note_update_count)
          end

          should "be rate limited" do
            post_auth maintenance_user_count_fixes_path, @user
            assert_rate_limit("count_fixes:create", per_minute: 1, burst: 10)
          end

          should "not allow anonymous users" do
            post maintenance_user_count_fixes_path
            assert_response 403
          end
        end
      end
    end
  end
end
