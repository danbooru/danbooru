require "test_helper"

class PostDisapprovalTest < ActiveSupport::TestCase
  context "In all cases" do
    setup do
      @alice = create(:moderator_user)
    end

    context "a post disapproval" do
      setup do
        @post1 = create(:pending_post)
        @post2 = create(:pending_post)
      end

      should "not allow blank messages" do
        @post_disapproval = create(:post_disapproval, post: @post1, message: "")
        assert_nil(@post_disapproval.message)
      end

      should "not be allowed on an active post" do
        @post_disapproval = build(:post_disapproval, post: create(:post), user: @alice)

        assert_equal(false, @post_disapproval.valid?)
        assert_equal(["is already active and cannot be disapproved"], @post_disapproval.errors[:post])
      end

      should "not allow disapproving the same post twice" do
        create(:post_disapproval, post: @post1, user: @alice)
        disapproval = build(:post_disapproval, post: @post1, user: @alice)

        assert_equal(false, disapproval.valid?)
        assert_equal(["have already hidden this post"], disapproval.errors[:user])
      end

      context "made by alice" do
        setup do
          @disapproval = create(:post_disapproval, user: @alice, post: @post1)
        end

        context "when the current user is alice" do
          should "remove the associated post from alice's moderation queue" do
            assert_not(Post.available_for_moderation(@alice, :unseen).map(&:id).include?(@post1.id))
            assert(Post.available_for_moderation(@alice, :unseen).map(&:id).include?(@post2.id))
          end

          should "list only the associated post as seen" do
            assert_equal([@post1.id], Post.available_for_moderation(@alice, :seen).map(&:id))
          end
        end

        context "when the current user is not the disapprover" do
          should "not remove the associated post from the disapprover's moderation queue" do
            @mod = create(:moderator_user)

            assert(Post.available_for_moderation(@mod, :unseen).map(&:id).include?(@post1.id))
            assert(Post.available_for_moderation(@mod, :unseen).map(&:id).include?(@post2.id))
          end
        end
      end

      context "when pruning" do
        should "prune old disapprovals" do
          @user = create(:user)
          @post = create(:pending_post)
          create(:post_disapproval, user: @user, post: @post, created_at: 2.months.ago)
          assert_difference("PostDisapproval.count", -1) do
            PostDisapproval.prune!
          end
        end

        should "not prune recent disapprovals" do
          @user = create(:user)
          @post = create(:pending_post)
          @disapproval = create(:post_disapproval, user: @user, post: @post, created_at: 7.days.ago)
          assert_no_difference("PostDisapproval.count") do
            PostDisapproval.prune!
          end
        end
      end

      context "#search" do
        should "search by reason and message" do
          @approver = create(:approver)
          @post1 = create(:pending_post)
          @post2 = create(:pending_post)
          disapproval1 = create(:post_disapproval, user: @approver, post: @post1, reason: "breaks_rules")
          disapproval2 = create(:post_disapproval, user: @approver, post: @post2, reason: "poor_quality", message: "bad anatomy")

          assert_search_equals([disapproval1], reason: "breaks_rules")
          assert_search_equals([disapproval2], message: "bad anatomy")
        end
      end
    end

    context "post deletions" do
      should "not prune disapprovals" do
        @post = create(:pending_post)
        @user = create(:moderator_user)
        create(:post_disapproval, user: @user, post: @post, message: "test")
        assert_equal(1, PostDisapproval.where(post: @post).size)
        @post.delete!("blah", user: @user)
        assert_equal(1, PostDisapproval.where(post: @post).size)
      end
    end

    context "post appeals" do
      should "prune disapprovals" do
        @post = create(:pending_post)
        @user = create(:moderator_user)
        create(:post_disapproval, user: @user, post: @post, message: "test")
        assert_equal(1, PostDisapproval.where(post: @post).size)
        @post.delete!("blah", user: @user)

        create(:post_appeal, post: @post, creator: @user)

        assert_equal(0, PostDisapproval.where(post: @post).size)
      end
    end

    context "post flags" do
      should "prune disapprovals" do
        @post = create(:pending_post)
        @user = create(:moderator_user)
        create(:post_disapproval, user: @user, post: @post, message: "test")
        assert_equal(1, PostDisapproval.where(post: @post).size)

        create(:post_approval, post: @post, user: @user)
        create(:post_flag, post: @post, creator: @user)

        assert_equal(0, PostDisapproval.where(post: @post).size)
      end
    end

    context "during validation" do
      subject { build(:post_disapproval) }

      should validate_inclusion_of(:reason).in_array(%w[disinterest poor_quality breaks_rules])
      should validate_length_of(:message).is_at_most(140)
    end

    context "when normalizing the message" do
      should normalize_attribute(:message).from(" ").to(nil)
      should normalize_attribute(:message).from("  \u200B  ").to(nil)
      should normalize_attribute(:message).from(" foo ").to("foo")
      should normalize_attribute(:message).from("foo\tbar").to("foo bar")
      should normalize_attribute(:message).from("foo\nbar").to("foo\r\nbar")
      should normalize_attribute(:message).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))
    end
  end
end
