require "test_helper"

class UserNameChangeRequestTest < ActiveSupport::TestCase
  context "For user name changes" do
    setup do
      @admin = create(:admin_user)
      @requester = create(:user, name: "provence")
    end

    context "creating a new request" do
      should "change the user's name" do
        @change_request = create(:user_name_change_request, user_id: @requester.id, original_name: @requester.name, desired_name: "abc")
        assert_equal("abc", @requester.reload.name)
      end

      should "not allow renaming the system user" do
        req = build(:user_name_change_request, user: User.system, original_name: User.system.name, desired_name: "abc", updater: create(:superadmin_user))

        assert_equal(false, req.save)
        assert_equal(["The system account can't be renamed"], req.errors.full_messages)
        assert_equal(Danbooru.config.system_user, User.system.reload.name)
      end

      should "only allow one name change per week" do
        create(:user_name_change_request, user: @requester, original_name: "provence", desired_name: "abc")
        req = build(:user_name_change_request, user: @requester.reload, original_name: "abc", desired_name: "def", updater: @requester)

        assert_equal(false, req.save)
        assert_equal(["You can only submit one name change request per week"], req.errors.full_messages)

        travel(8.days)
        assert_equal(true, req.save)
        assert_equal("def", @requester.reload.name)
      end

      should "allow a user whose name is invalid to change it again in the same week" do
        create(:user_name_change_request, user: @requester, original_name: "provence", desired_name: "abc")
        @requester.update_columns(name: "foo__bar") # rubocop:disable Rails/SkipsModelValidations
        req = build(:user_name_change_request, user: @requester.reload, original_name: "foo__bar", desired_name: "def", updater: @requester)

        assert_equal(true, req.save)
        assert_equal("def", @requester.reload.name)
      end

      should "not validate if the desired name already exists" do
        assert_difference("UserNameChangeRequest.count", 0) do
          user = create(:user)
          req = build(:user_name_change_request, user: user, original_name: user.name, desired_name: @requester.name)
          req.valid?

          assert_equal(["Desired name already taken"], req.errors.full_messages)
        end
      end

      should "not allow taking a name another user recently changed away from" do
        create(:user_name_change_request, user: @requester, original_name: "provence", desired_name: "abc")

        user = create(:user)
        req = build(:user_name_change_request, user: user, original_name: user.name, desired_name: "Provence")

        assert_equal(false, req.valid?)
        assert_equal(["Desired name was recently used by another user"], req.errors.full_messages)

        travel(11.months)
        assert_equal(false, req.valid?)
        assert_equal(["Desired name was recently used by another user"], req.errors.full_messages)
      end

      should "allow taking a name another user changed away from more than a year ago" do
        create(:user_name_change_request, user: @requester, original_name: "provence", desired_name: "abc")

        travel_to(1.year.from_now + 1.day) do
          user = create(:user)
          req = build(:user_name_change_request, user: user, original_name: user.name, desired_name: "provence")

          assert_equal(true, req.valid?)
        end
      end

      should "allow a moderator to give a stolen name back to its original owner" do
        alice = create(:user, name: "alice")
        create(:user_name_change_request, user: alice, original_name: "alice", desired_name: "alice2")
        bob = create(:user, name: "bob")
        bob.update_columns(name: "alice") # rubocop:disable Rails/SkipsModelValidations -- name stolen before old names were reserved

        create(:user_name_change_request, user: bob, updater: @admin, original_name: "alice", desired_name: "bob")
        create(:user_name_change_request, user: alice.reload, updater: @admin, original_name: "alice2", desired_name: "alice")

        assert_equal("alice", alice.reload.name)
      end

      should "allow the user to change back to their own old name" do
        create(:user_name_change_request, user: @requester, original_name: "provence", desired_name: "abc")

        travel_to(2.weeks.from_now) do
          create(:user_name_change_request, user: @requester.reload, original_name: "abc", desired_name: "provence")
          assert_equal("provence", @requester.reload.name)
        end
      end

      should "not convert the desired name to lower case" do
        create(:user_name_change_request, user: @requester, original_name: "provence.", desired_name: "Provence")

        assert_equal("Provence", @requester.name)
      end

      should "allow the user to change the case of their name" do
        create(:user_name_change_request, user: @requester, original_name: "provence", desired_name: "Provence")

        assert_equal("Provence", @requester.name)
      end
    end
  end
end
