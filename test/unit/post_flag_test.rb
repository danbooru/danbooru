require "test_helper"

class PostFlagTest < ActiveSupport::TestCase
  context "PostFlag: " do
    context "the category of a flag" do
      should "match the same flags as searching by category" do
        assert_equal(:rejected, build(:post_flag, reason: "Unapproved in three days after returning to moderation queue").category)
        assert_equal(:normal, build(:post_flag, reason: "bad: Unapproved in three days after returning to moderation queue").category)
      end
    end

    context "a user with unlimited flags" do
      should "be able to flag an unlimited number of posts" do
        @user = create(:approver)

        assert_equal(Float::INFINITY, @user.flag_limit)
        assert_equal(false, @user.is_flag_limited?)

        assert_nothing_raised do
          create_list(:post_flag, 6, creator: @user, status: :pending)
        end
      end
    end

    context "a basic user" do
      should "be able to flag up to 5 posts at once" do
        @user = create(:user)
        @flags = create_list(:post_flag, 5, creator: @user, status: :pending)
        @flag = build(:post_flag, creator: @user, status: :pending)

        assert_equal(false, @flag.valid?)
        assert_equal(["have reached your flag limit"], @flag.errors[:creator])
      end

      should "have early rejected flags count against their flag limit" do
        @user = create(:user)

        create(:post_flag, creator: @user, status: :pending)
        assert_equal(1, @user.post_flags.active.count)

        create(:post_flag, creator: @user, status: :rejected)
        assert_equal(2, @user.post_flags.active.count)

        create(:post_flag, creator: @user, status: :succeeded)
        assert_equal(2, @user.post_flags.active.count)

        create(:post_flag, creator: @user, status: :rejected, created_at: 4.days.ago)
        assert_equal(2, @user.post_flags.active.count)
      end
    end

    context "a user" do
      should "not be able to flag a post more than once" do
        @user = create(:user)
        @post = create(:post)
        @post_flag = create(:post_flag, post: @post, creator: @user)
        @post_flag = build(:post_flag, post: @post, creator: @user)

        assert_equal(false, @post_flag.valid?)
        assert_equal(["have already flagged this post"], @post_flag.errors[:creator_id])
      end

      should "not be able to flag a post that someone else flagged after it was loaded" do
        @post = create(:post)
        stale_post = Post.find(@post.id)
        create(:post_flag, post: @post)
        @post_flag = build(:post_flag, post: stale_post, creator: create(:moderator_user))

        assert_equal(false, @post_flag.save)
        assert_equal(["Post is already flagged"], @post_flag.errors.full_messages)
        assert_equal(1, @post.reload.flags.count)
      end

      should "not edit the post's tags when flagging it" do
        @post = create(:post, tag_string: "aaa")
        create(:tag_implication, antecedent_name: "aaa", consequent_name: "bbb")

        create(:post_flag, post: @post)

        assert_equal("aaa", @post.reload.tag_string)
      end

      should "not be able to flag a deleted post" do
        @post = create(:deleted_post)
        @post_flag = build(:post_flag, post: @post)

        assert_equal(false, @post_flag.valid?)
        assert_equal(["Post is deleted and cannot be flagged"], @post_flag.errors.full_messages)
      end

      should "not be able to flag a pending post" do
        @post = create(:pending_post)
        @flag = build(:post_flag, post: @post)

        assert_equal(false, @flag.valid?)
        assert_equal(["Post is pending and cannot be flagged"], @flag.errors.full_messages)
      end

      should "not be able to flag a post in the cooldown period" do
        @mod = create(:moderator_user)
        @users = create_list(:user, 2)
        @post = create(:post)
        @flag1 = create(:post_flag, post: @post, creator: @users.first)
        create(:post_approval, post: @post, user: @mod)

        travel_to(Danbooru.config.moderation_period.from_now - 1.minute) do
          @flag2 = build(:post_flag, post: @post, reason: "something", creator: @users.second)
          assert_equal(false, @flag2.valid?)
          assert_match(/cannot be flagged more than once/, @flag2.errors[:post].join)
        end

        travel_to(Danbooru.config.moderation_period.from_now + 1.minute) do
          @flag3 = create(:post_flag, post: @post, reason: "something", creator: @users.second)
          assert(@flag3.errors.empty?)
        end
      end

      should "be able to flag a post in the cooldown period if they're a mod" do
        @post = create(:post)
        @flag1 = create(:post_flag, post: @post)

        create(:post_approval, post: @post)
        assert_equal(false, @post.reload.is_pending?)

        travel_to(Danbooru.config.moderation_period.from_now - 1.minute) do
          @flag2 = create(:post_flag, post: @post, reason: "something", creator: create(:approver))

          assert_equal(true, @flag2.valid?)
          assert_equal(true, @post.reload.is_flagged?)
        end
      end
    end

    context "during validation" do
      subject { build(:post_flag) }

      should define_enum_for(:status).with_default(:pending)
      should_not allow_value("").for(:reason)
      should_not allow_value(" ").for(:reason)
      should_not allow_value("\u200B").for(:reason)
      should validate_length_of(:reason).is_at_most(140)
    end

    context "when normalizing the reason" do
      should normalize_attribute(:reason).from(" ").to("")
      should normalize_attribute(:reason).from("  \u200B  ").to("")
      should normalize_attribute(:reason).from(" foo ").to("foo")
      should normalize_attribute(:reason).from("foo\tbar").to("foo bar")
      should normalize_attribute(:reason).from("foo\nbar").to("foo\r\nbar")
      should normalize_attribute(:reason).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))
    end
  end
end
