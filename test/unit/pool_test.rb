require "test_helper"

class PoolTest < ActiveSupport::TestCase
  setup do
    travel_to(1.month.ago) do
      @user = create(:user)
      CurrentUser.user = @user
    end
  end

  teardown do
    CurrentUser.user = nil
  end

  context "Searching pools" do
    should "only find pools by ID when the whole name is a number" do
      @pool = create(:pool)

      assert_equal(@pool, Pool.find_by_name(@pool.id.to_s))
      assert_nil(Pool.find_by_name("#{@pool.id}\nfoo"))
    end

    should "find pools by name" do
      @pool = create(:pool, name: "Test Pool")
      @pool2 = create(:pool, name: "Yuru_Yuri_-_\\\\Akarin!!//")

      assert_equal(@pool.id, Pool.find_by_name("test pool").id)
      assert_equal(@pool2.id, Pool.find_by_name("yuru_yuri_-_\\\\akarin!!//").id)
      assert_nil(Pool.find_by_name("test*"))
      assert_nil(Pool.find_by_name("*"))
      assert_nil(Pool.find_by_name("yuru_yuri_-_\\akarin!!//"))

      assert_search_equals(@pool, name_contains: "test pool")
      assert_search_equals(@pool, name_contains: "tes")
      assert_search_equals(@pool, name_matches: "test pool")
      assert_search_equals(@pool, name_matches: "testing pool")
      assert_search_equals([], name_matches: "tes")

      assert_search_equals(@pool2, name_contains: "Yuru_Yuri_-_\\\\Akarin!!//")
      assert_search_equals(@pool2, name_matches: "Yuru_Yuri_-_\\\\Akarin!!//")
    end

    should "find pools by post id" do
      @pool1 = create(:pool, name: "pool1")
      @pool2 = create(:pool, name: "pool2")
      @post1 = create(:post, tag_string: "pool:pool1")
      @post2 = create(:post, tag_string: "pool:pool2")

      assert_search_equals(@pool1, post_ids_include_any: @post1.id)
      assert_search_equals([@pool2, @pool1], post_ids_include_any: "#{@post1.id} #{@post2.id}")
    end

    should "find pools by post id count" do
      @pool1 = create(:pool, name: "pool1")
      @pool2 = create(:pool, name: "pool2")
      @post1 = create(:post, tag_string: "pool:pool1")
      @post2 = create(:post, tag_string: "pool:pool1")

      assert_search_equals(@pool1, post_id_count: 2)
    end

    should "find pools by post tags" do
      @pool1 = create(:pool, name: "pool1")
      @pool2 = create(:pool, name: "pool2")
      @post1 = create(:post, tag_string: "pool:pool1 bkub")
      @post2 = create(:post, tag_string: "pool:pool1 fumimi")
      @post3 = create(:post, tag_string: "pool:pool2 bkub fumimi")

      assert_search_equals([@pool2, @pool1], post_tags_match: "bkub")
      assert_search_equals([@pool2, @pool1], post_tags_match: "fumimi")
      assert_search_equals(@pool2, post_tags_match: "bkub fumimi")

      assert_equal(2, Pool.search({ post_tags_match: "bkub" }, current_user: User.anonymous).count)
      assert_equal(2, Pool.search({ post_tags_match: "fumimi" }, current_user: User.anonymous).count)
      assert_equal(1, Pool.search({ post_tags_match: "bkub fumimi" }, current_user: User.anonymous).count)
    end
  end

  context "Creating a pool" do
    setup do
      @posts = create_list(:post, 5)
      @pool = create(:pool, post_ids: @posts.map(&:id))
    end

    should "be a series by default" do
      assert_equal("series", Pool.new.category)
    end

    should "initialize the post count" do
      assert_equal(@posts.size, @pool.post_count)
    end
  end

  context "Reverting a pool" do
    setup do
      @p1 = create(:post)
      @p2 = create(:post)
      @u1 = create(:user, created_at: 1.month.ago)
      @u2 = create(:user, created_at: 1.month.ago)

      @pool = create(:pool)
      as(@u1) { @pool.add!(@p1) }
      as(@u2) { @pool.add!(@p2) }
    end

    should "have the correct versions" do
      assert_equal(3, @pool.reload.versions.size)
      assert_equal([], @pool.versions[0].post_ids)
      assert_equal([@p1.id], @pool.versions[1].post_ids)
      assert_equal([@p1.id, @p2.id], @pool.versions[2].post_ids)
      assert_equal([@p1.id, @p2.id], @pool.reload.post_ids)
    end

    should "update its post_ids" do
      @pool.revert_to(@pool.versions[1], attributes: %i[post_ids])
      assert_equal([@p1.id], @pool.post_ids)

      @pool.revert_to(@pool.versions[0], attributes: %i[post_ids])
      assert_equal([], @pool.reload.post_ids)
    end
  end

  context "Updating a pool" do
    setup do
      @pool = create(:pool, category: "series")
      @p1 = create(:post)
      @p2 = create(:post)
    end

    context "by adding a new post" do
      setup do
        @pool.add!(@p1)
      end

      context "by #attributes=" do
        setup do
          @pool.attributes = { post_ids: [@p1.id, @p2.id] }
          @pool.save
        end

        should "initialize the post count" do
          assert_equal(2, @pool.post_count)
        end
      end

      should "add the post to the pool" do
        assert_equal([@p1.id], @pool.post_ids)
      end

      should "increment the post count" do
        assert_equal(1, @pool.post_count)
      end

      context "to a pool that already has the post" do
        setup do
          @pool.add!(@p1)
        end

        should "not double add the post to the pool" do
          assert_equal([@p1.id], @pool.post_ids)
        end

        should "not double increment the post count" do
          assert_equal(1, @pool.post_count)
        end
      end

      context "to a deleted pool" do
        setup do
          @pool.update!(is_deleted: true)
          @pool.update(post_ids: @pool.post_ids + [@p2.id])
        end

        should "not add the post to the pool" do
          assert_equal(["You can't add posts to a deleted pool"], @pool.errors.full_messages)
          assert_equal([@p1.id], @pool.reload.post_ids)
        end
      end
    end

    context "by removing a post" do
      setup do
        @pool.add!(@p1)
      end

      context "that is in the pool" do
        setup do
          @pool.remove!(@p1)
        end

        should "remove the post from the pool" do
          assert_equal([], @pool.post_ids)
        end

        should "update the post count" do
          assert_equal(0, @pool.post_count)
        end
      end

      context "that is not in the pool" do
        setup do
          @pool.remove!(@p2)
        end

        should "not affect the pool" do
          assert_equal([@p1.id], @pool.post_ids)
        end

        should "not affect the post count" do
          assert_equal(1, @pool.post_count)
        end
      end
    end

    should "create new versions for each distinct user" do
      assert_equal(1, @pool.versions.size)

      user2 = create(:user)
      as(user2) { @pool.update!(post_ids: [@p1.id]) }
      assert_equal(2, @pool.reload.versions.size)
      assert_equal(user2.id, @pool.versions.last.updater_id)

      user3 = create(:user)
      as(user3) { @pool.update!(post_ids: [@p1.id, @p2.id]) }
      assert_equal(3, @pool.reload.versions.size)
      assert_equal(user3.id, @pool.versions.last.updater_id)
    end

    should "create a version if the name changes" do
      as(create(:user)) { @pool.update!(name: "blah") }
      assert_equal("blah", @pool.versions.last.name)
      assert_equal(2, @pool.versions.size)
    end

    should "not create a version if nothing changed" do
      as(create(:user)) { @pool.update!(post_ids: @pool.post_ids, name: @pool.name) }
      assert_equal(1, @pool.versions.size)
    end

    should "not create a version when adding a post that was already added by another request" do
      stale_pool = Pool.find(@pool.id)
      as(create(:user)) { @pool.add!(@p1) }
      as(create(:user)) { stale_pool.add!(@p1) }

      assert_equal([@p1.id], @pool.reload.post_ids)
      assert_equal(2, @pool.versions.size)
    end

    should "merge versions made by the same user within the same second" do
      second = 2.hours.from_now.change(usec: 0)
      travel_to(second + 0.1, with_usec: true) { @pool.update!(post_ids: [@p1.id]) }
      travel_to(second + 0.5, with_usec: true) { @pool.update!(post_ids: [@p1.id, @p2.id]) }

      assert_equal(2, @pool.versions.size)
      assert_equal([@p1.id, @p2.id], @pool.versions.last.added_post_ids)
    end

    should "know what its post ids were previously" do
      @pool.post_ids = [@p1.id]
      assert_equal([], @pool.post_ids_was)
    end

    should "not allow duplicate posts" do
      @pool.update!(category: "collection", post_ids: [@p1.id, @p2.id, @p2.id, @p1.id])
      assert_equal([@p1.id, @p2.id], @pool.post_ids)

      @pool.update!(category: "series", post_ids: [@p2.id, @p1.id, @p1.id, @p2.id])
      assert_equal([@p2.id, @p1.id], @pool.post_ids)
    end

    context "when validating names" do
      should normalize_attribute(:name).from("  A  B  ").to("A_B")
      should normalize_attribute(:name).from("__A__B__").to("A_B")
      should normalize_attribute(:name).from(" _A\t\r\n\u3000_\nB_ ").to("A_B")
      should normalize_attribute(:name).from("pokémon".unicode_normalize(:nfd)).to("pokémon".unicode_normalize(:nfc))

      should_not allow_value("foo,bar").for(:name)
      should_not allow_value("foo*bar").for(:name)
      should_not allow_value("123").for(:name)
      should_not allow_value("any").for(:name)
      should_not allow_value("none").for(:name)
      should_not allow_value("series").for(:name)
      should_not allow_value("collection").for(:name)
      should_not allow_value("___").for(:name)
      should_not allow_value("   ").for(:name)
      should_not allow_value("\u200B").for(:name)
      should_not allow_value("").for(:name)
      should_not allow_value("x").for(:name)
      should_not allow_value("xx").for(:name)
      should_not allow_value("x" * 171).for(:name)
      should_not allow_value("foo\u0001bar").for(:name).with_message("cannot contain non-printable characters")
    end

    context "when validating the name of an existing pool" do
      subject { create(:pool) }

      should_not allow_value(nil).for(:name).with_message("can't be blank")
    end

    context "when validating post_ids" do
      should_not allow_value(Pool::MAX_POST_COUNT.succ.times.to_a).for(:post_ids)
      should allow_value([]).for(:post_ids)
      should_not allow_value([0]).for(:post_ids).with_message("Can't add posts that don't exist: 0", against: :base)
      should_not allow_value([-1, 2**40]).for(:post_ids).with_message("Can't add posts that don't exist: -1 and 1099511627776", against: :base)
      should_not allow_value(["1abc"]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value(["10.0"]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([10.5]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([""]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([nil]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([true]).for(:post_ids).with_message("must only contain post IDs")
      should_not allow_value([[1]]).for(:post_ids).with_message("must only contain post IDs")

      should "not list every missing post when adding many posts that don't exist" do
        @pool.post_ids = (-12..-1).to_a

        assert_equal(false, @pool.valid?)
        assert_equal(["Can't add posts that don't exist: -12, -11, -10, -9, -8, -7, -6, -5, -4, -3, and 2 more"], @pool.errors[:base])
      end

      should "still allow edits when the pool already contains a missing post" do
        @pool.update!(post_ids: [@p1.id])
        @p1.destroy!

        assert_equal(true, @pool.update(post_ids: [@p1.id, @p2.id]))
        assert_equal([@p1.id, @p2.id], @pool.reload.post_ids)
      end
    end

    context "when validating the category" do
      should validate_inclusion_of(:category).in_array(%w[series collection])
    end

    context "when validating the description" do
      should validate_length_of(:description).is_at_most(20_000)

      should "not allow more than #{Pool::MAX_LINKS} links" do
        valid_description = (1..Pool::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        assert_equal(true, build(:pool, description: valid_description).valid?)

        invalid_pool = build(:pool, description: "#{valid_description} topic #1").tap(&:validate)
        assert_equal(["can't include more than #{Pool::MAX_LINKS} links"], invalid_pool.errors[:description])
      end

      should "not allow links longer than 2048 bytes" do
        pool = build(:pool, description: "https://www.example.com/#{"a" * 3000}").tap(&:validate)
        assert_equal(["can't include links longer than 2048 bytes"], pool.errors[:description])
      end
    end

    context "when normalizing the description" do
      should normalize_attribute(:description).from(" ").to("")
      should normalize_attribute(:description).from(nil).to("")
      should normalize_attribute(:description).from("  \u200B  ").to("")
      should normalize_attribute(:description).from(" foo ").to("foo")
      should normalize_attribute(:description).from("foo\tbar").to("foo bar")
      should normalize_attribute(:description).from("foo\nbar").to("foo\r\nbar")
      should normalize_attribute(:description).from("Pokémon".unicode_normalize(:nfd)).to("Pokémon".unicode_normalize(:nfc))
    end
  end

  context "An existing pool" do
    setup do
      @pool = create(:pool)
      @p1 = create(:post)
      @p2 = create(:post)
      @p3 = create(:post)
      @pool.add!(@p1)
      @pool.add!(@p2)
      @pool.add!(@p3)
    end

    should "find the neighbors for the first post" do
      assert_nil(@pool.previous_post_id(@p1.id))
      assert_equal(@p2.id, @pool.next_post_id(@p1.id))
    end

    should "find the neighbors for the middle post" do
      assert_equal(@p1.id, @pool.previous_post_id(@p2.id))
      assert_equal(@p3.id, @pool.next_post_id(@p2.id))
    end

    should "find the neighbors for the last post" do
      assert_equal(@p2.id, @pool.previous_post_id(@p3.id))
      assert_nil(@pool.next_post_id(@p3.id))
    end
  end

  context "The cover posts" do
    setup do
      @banned = create(:post, is_banned: true)
      @visible1 = create(:post)
      @visible2 = create(:post)
    end

    should "be the first post of each pool" do
      @pool1 = create(:pool, post_ids: [@visible2.id, @visible1.id])
      @pool2 = create(:pool, post_ids: [@visible1.id, @visible2.id])

      assert_equal({ @pool1 => @visible2, @pool2 => @visible1 }, Pool.cover_posts([@pool1, @pool2], @user))
    end

    should "skip nonexistent posts and posts the user can't see" do
      missing = create(:post)
      @pool = create(:pool, post_ids: [missing.id, @banned.id, @visible2.id, @visible1.id])
      missing.destroy!

      assert_equal(@visible2, Pool.cover_posts([@pool], @user)[@pool])
    end

    should "skip the first post if the user can't see it" do
      @pool = create(:pool, post_ids: [@banned.id, @visible1.id])

      assert_equal(@visible1, Pool.cover_posts([@pool], @user)[@pool])
    end

    should "include banned posts for users who can see them" do
      @pool = create(:pool, post_ids: [@banned.id, @visible1.id])

      assert_equal(@banned, Pool.cover_posts([@pool], create(:approver))[@pool])
    end

    should "be nil if the user can't see any posts" do
      @pool = create(:pool, post_ids: [@banned.id])

      assert_nil(Pool.cover_posts([@pool], @user)[@pool])
    end

    should "only check the first 100 posts" do
      @pool = build(:pool, post_ids: [*(1..100).map { |n| 999_999_000 + n }, @visible1.id])
      @pool.save!(validate: false)

      assert_nil(Pool.cover_posts([@pool], @user)[@pool])
    end

    should "be nil for an empty pool" do
      @pool = create(:pool)

      assert_nil(Pool.cover_posts([@pool], @user)[@pool])
    end
  end
end
