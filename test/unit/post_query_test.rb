# frozen_string_literal: true

require "test_helper"

class PostQueryTest < ActiveSupport::TestCase
  context "PostQuery#error" do
    should "return nil for a valid search" do
      assert_nil(PostQuery.new("").error)
      assert_nil(PostQuery.new("touhou").error)
      assert_nil(PostQuery.new("~touhou ~blah* -score:>5 date:2026-11-21 order:score").error)
    end

    should "return what's wrong with an invalid search" do
      assert_equal("'foo' is not a valid integer", PostQuery.new("score:foo").error)
      assert_equal("'foo' is not a valid integer", PostQuery.new("touhou or -score:foo").error)
      assert_equal("'2026-13-01' is not a valid date", PostQuery.new("date:2026-13-01").error)
      assert_equal("order:id and order:score can't be used together.", PostQuery.new("order:id order:score").error)
      assert_equal("'random:foo' must be a number", PostQuery.new("random:foo").error)
    end
  end

  context "PostQuery#tag_name, #tag, #pool, and #favgroup" do
    should "return the item when it's the only one in the search" do
      tag = create(:tag, name: "touhou")
      pool = as(create(:user)) { create(:pool) }
      favgroup = create(:favorite_group)

      assert_equal("touhou", PostQuery.normalize("-touhou rating:g").tag_name)
      assert_equal(tag, PostQuery.normalize("-touhou rating:g").tag)
      assert_equal(pool, PostQuery.normalize("pool:#{pool.id}").pool)
      assert_equal(favgroup, PostQuery.normalize("favgroup:#{favgroup.id}").favgroup)
    end

    should "return nil for other searches" do
      create(:tag, name: "touhou")
      pool = as(create(:user)) { create(:pool) }
      favgroup = create(:favorite_group)

      assert_nil(PostQuery.normalize("touhou solo").tag_name)
      assert_nil(PostQuery.normalize("touhou solo").tag)
      assert_nil(PostQuery.normalize("pool:#{pool.id} solo").pool)
      assert_nil(PostQuery.normalize("favgroup:#{favgroup.id} solo").favgroup)
    end

    should "not return favorite groups the user can't see" do
      favgroup = create(:private_favorite_group)

      assert_nil(PostQuery.normalize("favgroup:#{favgroup.id}").favgroup)
      assert_equal(favgroup, PostQuery.normalize("favgroup:#{favgroup.id}", current_user: favgroup.creator).favgroup)
    end
  end

  context "PostQuery#replace_pools" do
    should "replace pool names with IDs" do
      pool = as(create(:user)) { create(:pool, name: "Cute_Pool") }

      assert_equal("pool:#{pool.id}", PostQuery.normalize("pool:cute_pool").replace_pools.to_s)
      assert_equal("pool:#{pool.id}", PostQuery.normalize("pool:#{pool.id}").replace_pools.to_s)
      assert_equal("foo (bar or -pool:#{pool.id}) ordpool:#{pool.id}", PostQuery.normalize("foo (bar or -pool:\"cute pool\") ordpool:cute_pool").replace_pools.to_s)
    end

    should "not change anything else" do
      as(create(:user)) { create(:pool, name: "cute_pool") }

      assert_equal("foo pool:any", PostQuery.normalize("foo pool:any").replace_pools.to_s)
      assert_equal("pool:cute_*", PostQuery.normalize("pool:cute_*").replace_pools.to_s)
      assert_equal("pool:doesnotexist", PostQuery.normalize("pool:doesnotexist").replace_pools.to_s)
    end
  end

  context "PostQuery#fast_count" do
    should "return 0 for a pool that doesn't exist" do
      assert_equal(0, PostQuery.normalize("pool:doesnotexist").fast_count)
    end

    should "ignore the cached count if skip_cache is true" do
      create(:post, tag_string: "aaa bbb")
      Cache.put("post-count:aaa bbb", 100, 1.minute)

      assert_equal(100, PostQuery.new("aaa bbb").fast_count)
      assert_equal(1, PostQuery.new("aaa bbb").fast_count(skip_cache: true))
    end

    should "use Postgres's estimate for all posts when there are many posts" do
      query = PostQuery.new("")
      estimate = query.estimated_row_count

      assert_not_equal(0, estimate)
      assert_equal(estimate, query.estimated_count(exact_count_threshold: 0))
      assert_equal(0, query.estimated_count(exact_count_threshold: estimate + 1))
    end
  end
end
