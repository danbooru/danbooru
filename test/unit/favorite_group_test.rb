require "test_helper"

class FavoriteGroupTest < ActiveSupport::TestCase
  setup do
    @fav_group = create(:favorite_group)
  end

  context "A new favorite group" do
    should "be public by default" do
      assert_equal(true, FavoriteGroup.new.is_public)
    end
  end

  context "searching by post id" do
    should "return the fav group" do
      posts = create_list(:post, 3)

      @fav_group.add(posts[0])
      assert_equal(@fav_group.id, FavoriteGroup.for_post(posts[0].id).first.id)

      @fav_group.add(posts[1])
      assert_equal(@fav_group.id, FavoriteGroup.for_post(posts[1].id).first.id)

      @fav_group.add(posts[2])
      assert_equal(@fav_group.id, FavoriteGroup.for_post(posts[2].id).first.id)
    end
  end

  context "Searching favgroups" do
    should "find favgroups by name" do
      @f1 = create(:favorite_group, name: "Test Group")
      @f2 = create(:favorite_group, name: "Yuru_Yuri_-_\\\\Akarin!!//")

      assert_search_equals(@f1, name_contains: "test group")
      assert_search_equals(@f1, name_contains: "tes")
      assert_search_equals(@f1, name_matches: "test group")
      assert_search_equals(@f1, name_matches: "testing group")
      assert_search_equals([],  name_matches: "tes")

      assert_search_equals(@f2, name_contains: "Yuru_Yuri_-_\\\\Akarin!!//")
      assert_search_equals(@f2, name_matches: "Yuru_Yuri_-_\\\\Akarin!!//")
    end

    should "treat an asterisk in name_contains as a wildcard" do
      favgroup = create(:favorite_group, name: "Test Group")

      assert_search_equals(favgroup, name_contains: "test*")
      assert_search_equals([], name_contains: "*test")
    end

    should "sort by the given order" do
      @fav_group.update!(name: "b", post_ids: [create(:post).id])
      favgroup2 = create(:favorite_group, name: "a")
      favgroup3 = create(:favorite_group, name: "c", post_ids: [create(:post).id, create(:post).id])
      favgroup2.update_columns(updated_at: 1.day.from_now) # rubocop:disable Rails/SkipsModelValidations

      assert_search_equals([favgroup2, @fav_group, favgroup3], order: "name")
      assert_search_equals([favgroup3, favgroup2, @fav_group], order: "created_at")
      assert_search_equals([favgroup2, favgroup3, @fav_group], order: "updated_at")
      assert_search_equals([favgroup3, @fav_group, favgroup2], order: "post_count")
    end
  end

  context "expunging a post" do
    should "remove it from all favorite groups" do
      @post = create(:post_with_file)

      @fav_group.add(@post)
      assert_equal([@post.id], @fav_group.post_ids)

      @post.expunge!(create(:admin_user))
      assert_equal([], @fav_group.reload.post_ids)
    end
  end

  context "adding a post to a favgroup" do
    should "not allow adding duplicate posts" do
      post = create(:post)

      @fav_group.add(post)
      assert_equal(true, @fav_group.valid?)
      assert_equal([post.id], @fav_group.reload.post_ids)

      @fav_group.add(post)
      assert_equal(false, @fav_group.valid?)
      assert_match(/Favgroup already contains post #{post.id}/, @fav_group.errors.full_messages.join)

      assert_equal([post.id], @fav_group.reload.post_ids)

      @fav_group.reload.update(post_ids: [post.id, post.id])
      assert_equal(false, @fav_group.valid?)
      assert_equal([post.id], @fav_group.reload.post_ids)
    end

    should "not add a post twice from an old copy of the favorite group" do
      post = create(:post)
      stale_fav_group = FavoriteGroup.find(@fav_group.id)

      assert_equal(true, @fav_group.add(post))
      assert_equal(false, stale_fav_group.add(post))
      assert_equal(["Favgroup already contains post #{post.id}"], stale_fav_group.errors.full_messages)
      assert_equal([post.id], @fav_group.reload.post_ids)
    end

    should "not allow adding nonexistent posts" do
      @fav_group.update(post_ids: [0])

      assert_equal(false, @fav_group.valid?)
      assert_equal([], @fav_group.reload.post_ids)
    end
  end

  context "during validation" do
    subject { build(:favorite_group) }

    context "of the name" do
      should normalize_attribute(:name).from("  A  B  ").to("A_B")
      should normalize_attribute(:name).from("__A__B__").to("A_B")
      should normalize_attribute(:name).from(" _A\t\r\n\u3000_\nB_ ").to("A_B")
      should normalize_attribute(:name).from("pokémon".unicode_normalize(:nfd)).to("pokémon".unicode_normalize(:nfc))

      should_not allow_value("foo,bar").for(:name).with_message("cannot contain commas")
      should_not allow_value("foo*bar").for(:name).with_message("cannot contain asterisks")
      should_not allow_value("123").for(:name).with_message("cannot contain only digits")
      should_not allow_value("_").for(:name)
      should_not allow_value("any").for(:name).with_message("cannot be 'any'")
      should_not allow_value("none").for(:name).with_message("cannot be 'none'")
      should_not allow_value("").for(:name)
      should_not allow_value("   ").for(:name)
      should_not allow_value("\u200B").for(:name)
      should_not allow_value("foo\u0001bar").for(:name).with_message("cannot contain non-printable characters")
      should_not allow_value("x" * 171).for(:name)

      should "not allow the same user to reuse a name, ignoring case" do
        create(:favorite_group, name: "Foo", creator: @fav_group.creator)
        favgroup = build(:favorite_group, name: "foo", creator: @fav_group.creator)

        assert_equal(false, favgroup.valid?)
        assert_equal(["has already been taken"], favgroup.errors[:name])
      end

      should "allow different users to use the same name" do
        create(:favorite_group, name: "foo")

        assert_equal(true, build(:favorite_group, name: "foo").valid?)
      end
    end

    context "of the number of favgroups" do
      setup do
        User.stubs(:favorite_group_limit).returns(1)
      end

      should "not allow members to have more favgroups than the limit" do
        favgroup = build(:favorite_group, creator: @fav_group.creator)

        assert_equal(false, favgroup.valid?)
        assert_equal(["You can only keep up to 1 favorite groups. Upgrade your account to create more."], favgroup.errors.full_messages)
      end

      should "not suggest an upgrade to users who already have a Gold account" do
        gold_user = create(:gold_user)
        create(:favorite_group, creator: gold_user)
        favgroup = build(:favorite_group, creator: gold_user)
        favgroup.valid?

        assert_equal(["You can only keep up to 1 favorite groups."], favgroup.errors.full_messages)
      end

      should "allow editing favgroups when the creator is at the limit" do
        assert_equal(true, @fav_group.update(name: "new name"))
      end
    end

    context "of privacy" do
      should_not allow_values(nil, "no").for(:is_public).with_message("must be true or false")

      should "not allow members to make a favgroup private" do
        @fav_group.is_public = false

        assert_equal(false, @fav_group.valid?)
        assert_equal(["Can't enable privacy without a Gold account"], @fav_group.errors.full_messages)
      end

      should "allow Gold users to make a favgroup private" do
        favgroup = create(:favorite_group, creator: create(:gold_user))

        assert_equal(true, favgroup.update(is_public: false))
      end

      should "keep favgroups private when the creator is demoted from Gold" do
        favgroup = create(:private_favorite_group)
        favgroup.creator.promote_to!(User::Levels::MEMBER, create(:moderator_user))

        assert_equal(User::Levels::MEMBER, favgroup.creator.reload.level)
        assert_equal(false, favgroup.reload.is_public)
      end

      should "allow former Gold users to edit favgroups that are already private" do
        favgroup = create(:private_favorite_group)
        favgroup.creator.update!(level: User::Levels::MEMBER)

        assert_equal(true, favgroup.update(name: "new name"))
      end
    end

    context "of the posts" do
      should_not allow_value(FavoriteGroup::MAX_POST_COUNT.succ.times.to_a).for(:post_ids)
      should allow_value([]).for(:post_ids)
      should_not allow_value(["1abc"]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value(["10.0"]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([10.5]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([""]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([nil]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([true]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([[1]]).for(:post_ids).with_message("must only contain post IDs")
    end
  end
end
