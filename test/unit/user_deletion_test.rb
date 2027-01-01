require "test_helper"

class UserDeletionTest < ActiveSupport::TestCase
  setup do
    @request = mock
    @request.stubs(:remote_ip).returns("1.1.1.1")
    @request.stubs(:user_agent).returns("Firefox")
    @request.stubs(:session).returns(session_id: "1234")
    @request.stubs(:query_parameters).returns({})
    @request.stubs(:delete).with(:user_id).returns(nil)
    @request.stubs(:delete).with(:last_authenticatd_at).returns(nil)
    @request.stubs(:reset_csrf_token)
  end

  context "an invalid user deletion" do
    context "for an invalid password" do
      should "fail" do
        @user = create(:user)
        @deletion = UserDeletion.new(user: @user, password: "wrongpassword", request: @request)
        @deletion.delete!
        assert_includes(@deletion.errors[:base], "Password is incorrect")
        assert_equal(false, @user.reload.is_deleted)
      end
    end

    context "for a moderator" do
      should "fail" do
        @user = create(:moderator_user)
        @deletion = UserDeletion.new(user: @user, password: "password", request: @request)
        @deletion.delete!
        assert_includes(@deletion.errors[:base], "Moderators cannot delete their account")
        assert_equal(false, @user.reload.is_deleted)
      end
    end

    context "for an admin" do
      should "fail" do
        @user = create(:admin_user)
        @deletion = UserDeletion.new(user: @user, password: "password", request: @request)
        @deletion.delete!
        assert_includes(@deletion.errors[:base], "Admins cannot delete their account")
        assert_equal(false, @user.reload.is_deleted)
      end
    end

    context "for the system user" do
      should "fail" do
        @deletion = UserDeletion.new(user: User.system, deleter: create(:superadmin_user), request: @request)
        @deletion.delete!
        assert_includes(@deletion.errors[:base], "The system account can't be deleted")
        assert_equal(false, User.system.is_deleted)
      end
    end

    context "for a banned user" do
      should "fail" do
        @user = create(:banned_user)
        @deletion = UserDeletion.new(user: @user, password: "password", request: @request)
        @deletion.delete!
        assert_includes(@deletion.errors[:base], "You cannot delete your account if you are banned")
        assert_equal(false, @user.reload.is_deleted)
      end
    end
  end

  context "a valid user deletion" do
    setup do
      @user = create(:gold_user, :with_email, :with_2fa, name: "foo")
      @login_session = create(:login_session, user: @user)
      @api_key = create(:api_key, user: @user)
      @favorite = create(:favorite, user: @user)
      @forum_topic_visit = as(@user) { create(:forum_topic_visit, user: @user) }
      @saved_search = create(:saved_search, user: @user)
      @public_favgroup = create(:favorite_group, creator: @user, is_public: true)
      @private_favgroup = create(:favorite_group, creator: @user, is_public: false)
      @post_downvote = create(:post_vote, score: -1)
      @post_upvote = create(:post_vote, score: 1)
      @active_login_session = create(:login_session, user: @user, status: :active)
      @inactive_login_session = create(:login_session, user: @user, status: :logged_out)
      @request.stubs(:session).returns(user_id: @user.id, login_id: @login_session.login_id)
      @deletion = UserDeletion.new(user: @user, password: "password", request: @request)
    end

    should "blank out the email" do
      perform_enqueued_jobs { @deletion.delete! }
      assert_nil(@user.reload.email_address)
      assert_equal(false, ModAction.email_address_update.exists?)
      assert_performed_jobs(0, only: MailDeliveryJob)
    end

    should "rename the user" do
      @deletion.delete!
      assert_equal("user_#{@user.id}", @user.reload.name)
    end

    should "mark the user as deleted" do
      @deletion.delete!
      assert_equal(true, @user.reload.is_deleted)
    end

    should "generate a user name change request" do
      @deletion.delete!
      assert_equal(1, @user.user_name_change_requests.count)
      assert_equal("foo", @user.user_name_change_requests.last.original_name)
      assert_equal("user_#{@user.id}", @user.user_name_change_requests.last.desired_name)
    end

    should "reset the password" do
      @deletion.delete!
      assert_equal(false, @user.authenticate_password("password"))
    end

    should "destroy the 2FA secret, backup codes, and last used 2FA code time" do
      @user.update!(totp_last_used_at: Time.zone.now)
      assert_equal(true, @user.totp_secret.present?)
      assert_equal(true, @user.backup_codes.present?)

      perform_enqueued_jobs { @deletion.delete! }

      assert_nil(@user.reload.totp_secret)
      assert_nil(@user.backup_codes)
      assert_nil(@user.totp_last_used_at)
    end

    should "reset the user's settings and clear when they were last active" do
      @user.update!(theme: "dark", custom_style: "body { color: red; }", per_page: 50, favorite_tags: "touhou", disable_tagged_filenames: true, last_logged_in_at: 1.day.ago, last_forum_read_at: 1.day.ago)
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal("auto", @user.reload.theme)
      assert_equal(true, @user.custom_style.blank?)
      assert_equal(20, @user.per_page)
      assert_equal(true, @user.favorite_tags.blank?)
      assert_equal(false, @user.disable_tagged_filenames)
      assert_nil(@user.last_logged_in_at)
      assert_nil(@user.last_forum_read_at)
    end

    should "not generate a modaction" do
      @deletion.delete!

      assert_equal(0, ModAction.user_delete.count)
    end

    should "remove the user's favorites if they have private favorites" do
      @user.update!(enable_private_favorites: true)
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.favorites.count)
      assert_equal(0, @user.reload.favorite_count)
    end

    should "not remove the user's favorites if they have public favorites" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(1, @user.favorites.count)
      assert_equal(1, @user.favorite_count)
    end

    should "remove the user's API keys" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.api_keys.count)
      assert_equal(0, @user.user_events.api_key_delete.count)
    end

    should "remove the user's forum topic visits" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.forum_topic_visits.count)
    end

    should "remove the user's saved searches" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.saved_searches.count)
    end

    should "remove the user's private favgroups but not their public favgroups" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.favorite_groups.is_private.count)
      assert_equal(1, @user.favorite_groups.is_public.count)
      assert_not_nil(@public_favgroup.reload)
    end

    should "only remove the user's downvotes if the don't have private votes enabled" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.post_votes.active.negative.count)
      assert_equal(1, @user.post_votes.active.positive.count)
    end

    should "remove both the user's upvotes and downvotes if they have private votes enabled" do
      @user.update!(enable_private_favorites: true)
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal(0, @user.post_votes.active.negative.count)
      assert_equal(0, @user.post_votes.active.positive.count)
    end

    should "log the user out of their current login session" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal("logged_out", @login_session.reload.status)
      assert_equal(true, @user.user_events.logout.exists?(login_session_id: @login_session.login_id))
      assert_equal(true, @user.user_events.user_deletion.exists?(login_session_id: @login_session.login_id))
    end

    should "revoke all other active login sessions" do
      perform_enqueued_jobs { @deletion.delete! }

      assert_equal("revoked", @active_login_session.reload.status)
      assert_equal("logged_out", @inactive_login_session.reload.status)
    end
  end

  context "deleting another user's account" do
    should "work for a superadmin" do
      @user = create(:user)
      @deletion = UserDeletion.new(user: @user, deleter: create(:superadmin_user))

      @deletion.delete!
      assert_equal("user_#{@user.id}", @user.reload.name)
      assert_equal(true, @user.is_deleted)
      assert_equal(false, UserEvent.user_deletion.exists?)
      assert_equal(false, UserEvent.logout.exists?)
      assert_equal("deleted user ##{@user.id}", ModAction.last.description)
      assert_equal(@deletion.deleter, ModAction.last.creator)
      assert_equal(@user, ModAction.last.subject)
      assert_equal(false, ModAction.user_name_change.exists?)
      assert_equal(true, ModAction.user_delete.exists?)
      assert_equal(1, ModAction.count)
    end

    should "not work for other users" do
      @user = create(:user)
      @deletion = UserDeletion.new(user: @user, deleter: create(:admin_user))

      @deletion.delete!
      assert_not_equal("user_#{@user.id}", @user.reload.name)
      assert_equal(false, @user.is_deleted)
      assert_equal(0, ModAction.count)
    end

    should "not work for a Gold account" do
      @user = create(:gold_user)
      @deletion = UserDeletion.new(user: @user, deleter: create(:superadmin_user))

      @deletion.delete!
      assert_equal(["You cannot delete a privileged account"], @deletion.errors[:base])
      assert_equal(false, @user.reload.is_deleted)
      assert_equal(0, ModAction.count)
    end

    should "only take the user's downvotes off the score once if the job runs twice" do
      user = create(:user)
      post = create(:post)
      create(:post_vote, user: user, post: post, score: -1)
      assert_equal([-1, -1], [post.reload.score, post.down_score])

      UserDeletion.new(user: user, deleter: create(:superadmin_user)).delete!
      perform_enqueued_jobs(only: DeleteUserJob)
      DeleteUserJob.perform_now(User.find(user.id))

      assert_equal([0, 0], [post.reload.score, post.down_score])
    end

    should "keep other users from taking the user's old name for a year" do
      user = create(:user, name: "Carlos")
      assert_equal(true, UserDeletion.new(user: user, deleter: create(:superadmin_user)).delete!)

      new_user = build(:user, name: "carlos")
      assert_equal(false, new_user.valid?)
      assert_equal(["Name was recently used by another user"], new_user.errors.full_messages)

      travel_to(1.year.from_now + 1.day)
      assert_equal(true, new_user.valid?)
    end
  end

  context "undeleting a user's account" do
    should "restore the user's name and reset their password" do
      @user = create(:user, name: "fumimi", password: "hunter22")
      @deletion = UserDeletion.new(user: @user, deleter: create(:superadmin_user), password: "hunter22")

      @deletion.delete!
      assert_equal("user_#{@user.id}", @user.reload.name)
      assert_equal(true, @user.is_deleted)
      assert_equal(false, @user.authenticate_password("hunter22"))
      assert_equal("deleted user ##{@user.id}", ModAction.last.description)
      assert_equal("user_delete", ModAction.last.category)
      assert_equal(@deletion.deleter, ModAction.last.creator)
      assert_equal(@user, ModAction.last.subject)

      @deletion.undelete!
      assert_equal("fumimi", @user.reload.name)
      assert_equal(false, @user.is_deleted)
      assert_equal(true, @user.authenticate_password("hunter22"))
      assert_equal("undeleted user ##{@user.id}", ModAction.last.description)
      assert_equal("user_undelete", ModAction.last.category)
      assert_equal(@deletion.deleter, ModAction.last.creator)
      assert_equal(@user, ModAction.last.subject)
    end

    should "restore the user's latest name if they had changed their name before" do
      @user = create(:user, name: "old_name", password: "hunter22")
      create(:user_name_change_request, user: @user, original_name: "old_name", desired_name: "new_name")
      @deletion = UserDeletion.new(user: @user, deleter: create(:superadmin_user), password: "hunter22")

      @deletion.delete!
      @deletion.undelete!
      assert_equal("new_name", @user.reload.name)
    end

    should "not work if someone else has taken their old name" do
      @user = create(:user, name: "fumimi")
      @deletion = UserDeletion.new(user: @user, deleter: create(:superadmin_user), password: "hunter22")
      @deletion.delete!

      other_user = create(:user)
      create(:user_name_change_request, user: other_user, original_name: other_user.name, desired_name: "fumimi", updater: create(:moderator_user))

      error = assert_raises(ActiveRecord::RecordInvalid) { @deletion.undelete! }
      assert_equal(["Desired name already taken"], error.record.errors.full_messages)
      assert_equal(true, @user.reload.is_deleted)
      assert_equal("user_#{@user.id}", @user.name)
      assert_equal(false, @user.authenticate_password("hunter22"))
      assert_equal(false, ModAction.user_undelete.exists?)
    end

    should "not work without a new password" do
      @user = create(:user, name: "fumimi")
      @deletion = UserDeletion.new(user: @user, deleter: create(:superadmin_user))
      @user.update!(is_deleted: true)

      assert_raises(ActiveRecord::RecordInvalid) { @deletion.undelete! }
      assert_equal(true, @user.reload.is_deleted)
      assert_equal(0, ModAction.user_undelete.count)
    end
  end
end
