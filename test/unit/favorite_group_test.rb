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

    should "not allow adding nonexistent posts" do
      @fav_group.update(post_ids: [0])

      assert_equal(false, @fav_group.valid?)
      assert_equal([], @fav_group.reload.post_ids)
    end
  end

  context "when validating names" do
    subject { build(:favorite_group) }

    should normalize_attribute(:name).from("  A  B  ").to("A_B")
    should normalize_attribute(:name).from("__A__B__").to("A_B")
    should normalize_attribute(:name).from(" _A\t\r\n\u3000_\nB_ ").to("A_B")
    should normalize_attribute(:name).from("pokémon".unicode_normalize(:nfd)).to("pokémon".unicode_normalize(:nfc))

    should_not allow_value("foo,bar").for(:name)
    should_not allow_value("foo*bar").for(:name)
    should_not allow_value("123").for(:name)
    should_not allow_value("_").for(:name)
    should_not allow_value("any").for(:name)
    should_not allow_value("none").for(:name)
    should_not allow_value("").for(:name)
    should_not allow_value("   ").for(:name)
    should_not allow_value("\u200B").for(:name)
    should_not allow_value("x" * 171).for(:name)
  end

  context "when validating post_ids" do
    subject { build(:favorite_group) }

    should_not allow_value(FavoriteGroup::MAX_POST_COUNT.succ.times.to_a).for(:post_ids)
  end
end
