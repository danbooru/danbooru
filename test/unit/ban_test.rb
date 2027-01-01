require "test_helper"

class BanTest < ActiveSupport::TestCase
  context "A ban" do
    context "deleting user data" do
      setup do
        @banner = create(:moderator_user)
        @bannee = create(:user)
      end

      should "delete the user's pending posts" do
        @pending_post = create(:pending_post, uploader: @bannee)
        @active_post = create(:post)
        create(:ban, user: @bannee, banner: @banner, delete_posts: true, post_deletion_reason: "off-topic")

        assert_equal("deleted", @pending_post.reload.status)
        assert_equal("off-topic", @pending_post.flags.last.reason)
        assert_equal("active", @active_post.reload.status)
        assert(ModAction.exists?(category: "post_delete", subject: @pending_post, creator: @banner))
      end

      should "delete the user's comments" do
        @comment = create(:comment, creator: @bannee)

        create(:ban, user: @bannee, banner: @banner, delete_comments: true)
        assert(@comment.reload.is_deleted)
        assert(ModAction.exists?(category: "comment_delete", subject: @comment, creator: @banner))
      end

      should "delete the user's forum posts" do
        @forum_topic = create(:forum_topic, creator: @bannee, original_post: build(:forum_post, creator: @bannee))
        @other_forum_topic = create(:forum_topic, original_post: build(:forum_post))
        @other_forum_post = create(:forum_post, creator: @bannee, topic: @other_forum_topic)
        create(:ban, user: @bannee, banner: @banner, delete_forum_posts: true)

        assert_equal(true, @forum_topic.reload.is_deleted)
        assert_equal(@banner, @forum_topic.updater)

        assert_equal(true, @forum_topic.original_post.is_deleted)
        assert_equal(@banner, @forum_topic.original_post.updater)

        assert_equal(false, @other_forum_topic.is_deleted)
        assert_equal(false, @other_forum_topic.original_post.is_deleted)

        assert_equal(true, @other_forum_post.reload.is_deleted)
        assert_equal(@banner, @other_forum_post.updater)

        assert(ModAction.exists?(category: "forum_topic_delete", subject: @forum_topic, creator: @banner))
        assert(ModAction.exists?(category: "forum_post_delete", subject: @other_forum_post, creator: @banner))
      end

      should "require a reason when deleting posts" do
        @pending_post = create(:pending_post, uploader: @bannee)
        @ban = build(:ban, user: @bannee, banner: @banner, delete_posts: true, post_deletion_reason: " ")

        assert_not(@ban.save)
        assert_equal(["Post deletion reason can't be blank"], @ban.errors.full_messages)
        assert_equal("pending", @pending_post.reload.status)
      end

      should "not allow mods to delete votes" do
        @comment_vote = create(:comment_vote, user: @bannee)
        @post_vote = create(:post_vote, user: @bannee)
        @ban = build(:ban, user: @bannee, banner: @banner, delete_post_votes: true, delete_comment_votes: true)

        assert_not(@ban.save)
        assert_equal(["Delete post votes is not allowed by Moderator", "Delete comment votes is not allowed by Moderator"], @ban.errors.full_messages)
        assert_not(@comment_vote.reload.is_deleted)
        assert_not(@post_vote.reload.is_deleted)
      end

      should "allow admins to delete votes" do
        @comment_vote = create(:comment_vote, user: @bannee)
        @post_vote = create(:post_vote, user: @bannee)
        @banner = create(:admin_user)

        create(:ban, user: @bannee, banner: @banner, delete_post_votes: true, delete_comment_votes: true)
        assert(@comment_vote.reload.is_deleted)
        assert(@post_vote.reload.is_deleted)
        assert(ModAction.exists?(category: "post_vote_delete", subject: @post_vote, creator: @banner))
        assert(ModAction.exists?(category: "comment_vote_delete", subject: @comment_vote, creator: @banner))
      end

      should "not delete anything unwanted" do
        @post = create(:pending_post, uploader: @bannee)
        @comment = create(:comment, creator: @bannee)
        @forum_post = create(:forum_post, creator: @bannee)
        @post_vote = create(:post_vote, user: @bannee)
        create(:ban, user: @bannee, banner: @banner)

        assert(@post.reload.status == "pending")
        assert_not(@comment.reload.is_deleted)
        assert_not(@forum_post.reload.is_deleted)
        assert_not(@post_vote.reload.is_deleted)
      end

      should "not ban the user or delete anything if an option isn't true or false" do
        @comment = create(:comment, creator: @bannee)
        @ban = build(:ban, user: @bannee, banner: @banner, delete_comments: "no")

        assert_not(@ban.save)
        assert_equal(["Delete comments must be true or false"], @ban.errors.full_messages)
        assert_equal(false, @comment.reload.is_deleted)
        assert_equal(false, @bannee.reload.is_banned?)
      end

      should "not delete data more than 3 days old" do
        @comment = create(:comment, creator: @bannee, created_at: 4.days.ago)
        create(:ban, user: @bannee, delete_comments: true)

        assert_not(@comment.reload.is_deleted)
      end

      should "not delete posts, forum posts, or votes more than 3 days old" do
        post, topic, forum_post, post_vote, comment_vote = travel_to(4.days.ago) do
          [
            create(:post, uploader: @bannee, is_pending: true),
            create(:forum_topic, creator: @bannee),
            create(:forum_post, creator: @bannee),
            create(:post_vote, user: @bannee),
            create(:comment_vote, user: @bannee),
          ]
        end

        create(
          :ban,
          user: @bannee,
          banner: create(:admin_user),
          delete_posts: true,
          post_deletion_reason: "off-topic",
          delete_forum_posts: true,
          delete_post_votes: true,
          delete_comment_votes: true,
        )

        assert_equal(false, post.reload.is_deleted?)
        assert_equal(false, topic.reload.is_deleted?)
        assert_equal(false, forum_post.reload.is_deleted?)
        assert_equal(false, post_vote.reload.is_deleted?)
        assert_equal(false, comment_vote.reload.is_deleted?)
      end
    end

    should "set the is_banned flag on the user" do
      ban = create(:ban)
      assert_equal(true, ban.user.reload.is_banned?)
    end

    should "not allow the user to be banned twice" do
      user = create(:user)
      ban1 = create(:ban, user: user)
      ban2 = build(:ban, user: user)

      assert_equal(false, ban2.save)
      assert_equal(["User is already banned"], ban2.errors.full_messages)
    end

    should "demote a banned moderator to member" do
      admin = create(:admin_user)
      mod = create(:moderator_user)
      create(:ban, user: mod, banner: admin)

      assert_equal(User::Levels::MEMBER, mod.reload.level)
      assert_equal(true, mod.is_banned?)
      assert(ModAction.exists?(category: "user_level_change", subject: mod, creator: admin))
      assert(mod.dmails.exists?(title: "Your account has been updated"))
    end

    should "demote a banned admin to member" do
      owner = create(:superadmin_user)
      admin = create(:admin_user)
      create(:ban, user: admin, banner: owner)

      assert_equal(User::Levels::MEMBER, admin.reload.level)
      assert_equal(true, admin.is_banned?)
    end

    should "demote a banned admin when banned by the system user" do
      admin = create(:admin_user)
      create(:ban, user: admin, banner: User.system)

      assert_equal(User::Levels::MEMBER, admin.reload.level)
      assert_equal(true, admin.is_banned?)
    end

    should "not demote banned non-staff users" do
      builder = create(:builder_user)
      create(:ban, user: builder, banner: create(:moderator_user))

      assert_equal(User::Levels::BUILDER, builder.reload.level)
      assert_not(ModAction.exists?(category: "user_level_change", subject: builder))
    end

    should "not restore the user's level when the ban is removed" do
      mod = create(:moderator_user)
      ban = create(:ban, user: mod, banner: create(:admin_user))
      ban.destroy!

      assert_equal(User::Levels::MEMBER, mod.reload.level)
      assert_equal(false, mod.is_banned?)
    end

    should "not restore the user's level when the ban expires" do
      mod = create(:moderator_user)
      create(:ban, user: mod, banner: create(:admin_user), duration: 1.day)
      assert_equal(true, mod.reload.is_banned?)

      travel_to(2.days.from_now) { PruneBansJob.perform_now }
      assert_equal(false, mod.reload.is_banned?)
      assert_equal(User::Levels::MEMBER, mod.level)
    end

    should "initialize the expiration date" do
      ban = create(:ban)
      assert_not_nil(ban.expires_at)
    end

    should "create a mod action" do
      user = create(:user)
      ban = create(:ban, user: user, duration: 100.years, reason: "lol")

      assert_equal("banned <@#{user.name}> forever: lol", ModAction.last.description)
      assert_equal("user_ban", ModAction.last.category)
      assert_equal(user, ModAction.last.subject)
      assert_equal(ban.banner, ModAction.last.creator)
    end

    should "update the user's feedback" do
      user = create(:user)
      ban = create(:ban, user: user, duration: 100.years, reason: "lol")

      assert_equal(1, user.feedback.negative.count)
      assert_equal("Banned forever: lol", user.feedback.last.body)
    end

    should "send the user a dmail" do
      user = create(:user)
      ban = create(:ban, user: user, duration: 100.years, reason: "lol")

      assert_equal(1, user.dmails.count)
      assert_equal("You have been banned", user.dmails.last.title)
      assert_equal("You have been banned forever: lol", user.dmails.last.body)
    end

    context "Updating a ban" do
      should "unban the user if the ban is reduced" do
        @mod = create(:moderator_user)
        @ban = create(:ban, created_at: 6.months.ago, duration: 1.year)
        assert_equal(true, @ban.user.reload.is_banned?)

        @ban.update!(duration: 1.day, updater: @mod)
        assert_equal(false, @ban.user.reload.is_banned?)

        assert_equal("updated ban duration from 1 year to 1 day for <@#{@ban.user.name}>", ModAction.last.description)
        assert_equal("user_ban_update", ModAction.last.category)
        assert_equal(@ban.user, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end

      should "keep the user banned if an active ban is extended" do
        @mod = create(:moderator_user)
        @ban = create(:ban, created_at: 1.month.ago, duration: 3.months)
        assert_equal(true, @ban.user.reload.is_banned?)

        @ban.update!(duration: 1.year, updater: @mod)
        assert_equal(true, @ban.user.reload.is_banned?)

        assert_equal("updated ban duration from 3 months to 1 year for <@#{@ban.user.name}>", ModAction.last.description)
        assert_equal("user_ban_update", ModAction.last.category)
        assert_equal(@ban.user, ModAction.last.subject)
        assert_equal(@mod, ModAction.last.creator)
      end

      should "not unban the user if they have another active ban" do
        @user = create(:user)
        @ban1 = create(:ban, user: @user, created_at: 1.week.ago, duration: 1.month)
        @ban2 = build(:ban, user: @user, created_at: 1.week.ago, duration: 3.months).tap { |ban| ban.save!(validate: false) }

        @ban1.update!(duration: 1.day)
        assert_equal(true, @user.reload.is_banned?)

        @ban2.update!(duration: 1.day)
        assert_equal(false, @user.reload.is_banned?)
      end

      should "fail if the ban is expired" do
        @mod = create(:moderator_user)
        @ban = create(:ban, created_at: 6.months.ago, duration: 1.day)

        @ban.update(duration: 1.year, updater: @mod)

        assert_equal("You can't update an expired ban", @ban.errors.full_messages.first)
        assert_equal(1.day, @ban.reload.duration)
      end
    end

    context "Destroying a ban" do
      should "create an unban mod action" do
        @ban = create(:ban)
        @banner = create(:moderator_user)
        assert_equal(true, @ban.user.is_banned?)

        @ban.updater = @banner
        @ban.destroy!

        assert_equal(false, @ban.user.reload.is_banned?)
        assert_match(/unbanned <@#{@ban.user.name}>/, ModAction.last.description)
        assert_equal(@ban.user, ModAction.last.subject)
        assert_equal(@banner, ModAction.last.creator)
      end

      should "not unban the user if they have another active ban" do
        @user = create(:user)
        @ban1 = create(:ban, user: @user, duration: 1.week)
        @ban2 = build(:ban, user: @user, duration: 1.month).tap { |ban| ban.save!(validate: false) }

        @ban1.destroy!
        assert_equal(true, @user.reload.is_banned?)

        @ban2.destroy!
        assert_equal(false, @user.reload.is_banned?)
      end

      should "fail if the ban is expired" do
        @ban = create(:ban, created_at: 6.months.ago, duration: 1.day)
        @banner = create(:moderator_user)

        @ban.updater = @banner
        @ban.destroy

        assert_equal(false, @ban.destroyed?)
        assert_equal("You can't update an expired ban", @ban.errors.full_messages.first)
      end
    end

    should "not allow banning the system user" do
      ban = build(:ban, user: User.system, banner: create(:superadmin_user))

      assert_equal(false, ban.save)
      assert_equal(["User is the system account and can't be banned"], ban.errors.full_messages)
      assert_equal(User::Levels::MODERATOR, User.system.reload.level)
    end

    context "when validating a ban" do
      subject { build(:ban) }

      should normalize_attribute(:reason).from(" \nfoo\tbar \n").to("foo bar")

      should allow_value(1.day.iso8601).for(:duration)
      should allow_value(3.days.iso8601).for(:duration)
      should allow_value(7.days.iso8601).for(:duration)
      should allow_value(1.month.iso8601).for(:duration)
      should allow_value(3.months.iso8601).for(:duration)
      should allow_value(6.months.iso8601).for(:duration)
      should allow_value(1.year.iso8601).for(:duration)
      should allow_value(100.years.iso8601).for(:duration)
      should_not allow_value(2.days.iso8601).for(:duration)

      should allow_value("x" * 600).for(:reason)
      should_not allow_value("x" * 601).for(:reason)
      should_not allow_value(" ").for(:reason)
      should_not allow_value(nil).for(:reason).with_message("can't be blank")

      should_not allow_values(nil, "no").for(:delete_posts).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:delete_forum_posts).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:delete_comments).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:delete_post_votes).with_message("must be true or false")
      should_not allow_values(nil, "no").for(:delete_comment_votes).with_message("must be true or false")
    end
  end

  context "Searching for a ban" do
    should "find a given ban" do
      ban = create(:ban)

      assert_search_equals(ban, user_name: ban.user.name, banner_name: ban.banner.name, reason: ban.reason, expired: false, order: :id_desc)
    end

    should "find bans by whether they've expired" do
      expired = travel_to(25.hours.ago) { create(:ban, duration: 1.day) }
      active = create(:ban, duration: 1.day)

      assert_search_equals([expired], expired: "true")
      assert_search_equals([active], expired: "false")
    end

    should "sort by expiration date" do
      long = create(:ban, duration: 1.year)
      short = create(:ban, duration: 1.day)
      medium = create(:ban, duration: 1.month)

      assert_search_equals([long, medium, short], order: "expires_at_desc")
    end
  end

  context "#user_name=" do
    should "set the user to ban by name" do
      user = create(:user, name: "spammer")

      assert_equal(user, build(:ban, user: nil, user_name: "Spammer").user)
    end

    should "not allow a user that doesn't exist" do
      ban = build(:ban, user: nil, user_name: "nobody")

      assert_equal(false, ban.valid?)
      assert_equal(["User must exist"], ban.errors.full_messages)
    end
  end

  context "#humanized_duration" do
    should "show the duration in the largest unit that fits" do
      assert_equal("3 days", build(:ban, duration: 3.days).humanized_duration)
      assert_equal("3 months", build(:ban, duration: 3.months).humanized_duration)
      assert_equal("1 year", build(:ban, duration: 1.year).humanized_duration)
      assert_equal("forever", build(:ban, duration: 100.years).humanized_duration)
    end

    should "be unknown for old bans with a negative duration" do
      assert_equal("unknown", build(:ban, duration: -3.days).humanized_duration)
    end
  end
end
