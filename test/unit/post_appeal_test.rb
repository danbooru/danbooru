require "test_helper"

class PostAppealTest < ActiveSupport::TestCase
  context "In all cases" do
    setup do
      @user = create(:user, upload_points: 1000)
    end

    context "a user" do
      setup do
        @post = create(:deleted_post, tag_string: "aaa")
      end

      should "not be able to appeal a post more than once" do
        @post_appeal = create(:post_appeal, post: @post, creator: @user)
        @post_appeal = build(:post_appeal, post: @post, creator: @user)

        assert_equal(false, @post_appeal.valid?)
        assert_includes(@post_appeal.errors.full_messages, "You have already appealed this post")
      end

      should "not edit the post's tags when appealing it" do
        create(:tag_implication, antecedent_name: "aaa", consequent_name: "bbb")

        create(:post_appeal, post: @post, creator: @user)

        assert_equal("aaa", @post.reload.tag_string)
      end

      should "not be able to appeal an active post" do
        @post.update!(is_deleted: false)
        @post_appeal = build(:post_appeal, post: @post, creator: @user)

        assert_equal(false, @post_appeal.valid?)
        assert_equal(["Post cannot be appealed"], @post_appeal.errors.full_messages)
      end

      should "not be able to appeal a post that was undeleted after it was loaded" do
        stale_post = Post.find(@post.id)
        create(:post_approval, post: @post)
        @post_appeal = build(:post_appeal, post: stale_post, creator: @user)

        assert_equal(false, @post_appeal.save)
        assert_equal(["Post cannot be appealed"], @post_appeal.errors.full_messages)
        assert_equal(true, @post.reload.is_active?)
      end

      should "not be able to appeal a banned post" do
        @post.update!(is_banned: true)
        @post_appeal = build(:post_appeal, post: @post, creator: @user)

        assert_equal(false, @post_appeal.valid?)
        assert_equal(["Post cannot be appealed"], @post_appeal.errors.full_messages)
      end

      should "not be able to appeal a level-restricted post" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          @post.update!(tag_string: "restricted_tag")
          @post_appeal = build(:post_appeal, post: @post, creator: @user)

          assert_equal(false, @post_appeal.valid?)
          assert_equal(["Post cannot be appealed"], @post_appeal.errors.full_messages)
        end
      end

      context "appeal limits" do
        context "for members" do
          should "not be able to appeal more than their upload limit" do
            create(:post, uploader: @user, created_at: 1.day.ago)
            create_list(:post_appeal, 5, creator: @user)

            assert_equal(15, @user.upload_limit.upload_slots)
            assert_equal(15, @user.upload_limit.used_upload_slots)

            @post_appeal = build(:post_appeal, creator: @user)
            assert_equal(false, @post_appeal.valid?)
            assert_equal(["have reached your appeal limit"], @post_appeal.errors[:creator])
          end
        end

        context "for users with unrestricted uploads" do
          should "not be able to appeal more than their limit" do
            @user = create(:contributor, upload_points: UploadLimit::MAXIMUM_POINTS)
            create(:post, uploader: @user, created_at: 1.day.ago)
            create_list(:post_appeal, 13, creator: @user) # rubocop:disable FactoryBot/ExcessiveCreateList

            assert_equal(40, @user.upload_limit.upload_slots)
            assert_equal(39, @user.upload_limit.used_upload_slots)

            @post_appeal = build(:post_appeal, creator: @user)
            assert_equal(false, @post_appeal.valid?)
            assert_equal(["have reached your appeal limit"], @post_appeal.errors[:creator])
          end
        end
      end

      context "validation" do
        subject { build(:post_appeal) }

        should define_enum_for(:status).with_default(:pending)
        should allow_value("").for(:reason)
        should validate_length_of(:reason).is_at_most(140)
      end

      context "normalization" do
        should normalize_attribute(:reason).from(" ").to("")
        should normalize_attribute(:reason).from(nil).to("")
        should normalize_attribute(:reason).from("  \u200B  ").to("")
        should normalize_attribute(:reason).from(" foo ").to("foo")
        should normalize_attribute(:reason).from("foo\tbar").to("foo bar")
        should normalize_attribute(:reason).from("foo\nbar").to("foo\r\nbar")
        should normalize_attribute(:reason).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))

        should "default to an empty reason" do
          assert_equal("", PostAppeal.new.reason)
        end
      end
    end
  end
end
