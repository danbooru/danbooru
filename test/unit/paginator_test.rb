require "test_helper"

class PaginatorTest < ActiveSupport::TestCase
  setup do
    @posts = create_list(:post, 5)
    CurrentUser.user = User.anonymous
  end

  teardown do
    CurrentUser.user = nil
  end

  context "sequential pagination (before)" do
    should "return the correct set of records" do
      expected_posts = Post.limit(3).order(id: :desc)
      posts = Post.paginate("b9999999", limit: 3)

      assert_equal(expected_posts.map(&:id), posts.map(&:id))
    end

    should "work for ids that are too large for the id column" do
      expected_posts = Post.limit(3).order(id: :desc)
      posts = Post.paginate("b99999999999999999999", limit: 3)

      assert_equal(expected_posts.map(&:id), posts.map(&:id))
    end

    should "return nothing for b0" do
      posts = Post.paginate("b0")
      assert_empty(posts.map(&:id))
    end
  end

  context "sequential pagination (after)" do
    should "return the correct set of records" do
      expected_posts = Post.limit(3).order(id: :asc).reverse
      posts = Post.paginate("a0", limit: 3)

      assert_equal(expected_posts.map(&:id), posts.map(&:id))
    end
  end

  context "sequential pagination (after) with an id that is too large for the id column" do
    should "return nothing" do
      assert_empty(Post.paginate("a99999999999999999999").map(&:id))
    end
  end

  context "sequential pagination for a table without an id column" do
    should "raise an error" do
      assert_raises(PaginationExtension::PaginationError) { AITag.paginate("a1").to_a }
      assert_raises(PaginationExtension::PaginationError) { PostEvent.paginate("b1000").to_a }
    end
  end

  context "numbered pagination" do
    should "return the correct set of records" do
      expected_posts = Post.limit(3).order(id: :desc)
      posts = Post.order(id: :desc).paginate("1", limit: 3)

      assert_equal(expected_posts.map(&:id), posts.map(&:id))
    end

    should "raise an error when exceeding the page limit" do
      assert_raises(PaginationExtension::PaginationError) do
        Post.paginate(10, page_limit: 5)
      end
    end

    should "count pages correctly" do
      assert_equal(5, Post.paginate(1, limit: 1).total_pages)
      assert_equal(3, Post.paginate(1, limit: 2).total_pages)
      assert_equal(2, Post.paginate(1, limit: 3).total_pages)
      assert_equal(2, Post.paginate(1, limit: 4).total_pages)
      assert_equal(1, Post.paginate(1, limit: 5).total_pages)
    end

    should "return an unknown number of pages when there are more than the page limit" do
      assert_equal(5, Post.paginate(1, limit: 1, page_limit: 5).total_pages)
      assert_equal(3, Post.paginate(1, limit: 2, page_limit: 3).total_pages)
      assert_equal(Float::INFINITY, Post.paginate(1, limit: 1, page_limit: 4).total_pages)
      assert_equal(Float::INFINITY, Post.paginate(1, limit: 2, page_limit: 2).total_pages)
    end

    should "return an unknown number of pages when there are more results than the cap" do
      assert_equal(5, Post.paginate(1, limit: 1, cap_count: 5).total_pages)
      assert_equal(Float::INFINITY, Post.paginate(1, limit: 1, cap_count: 4).total_pages)
      assert_equal(5, Post.paginate(1, limit: 1, page_limit: 2, cap_count: 5).total_pages)
    end

    should "count at most 20,000 results by default" do
      assert_equal(200, Tag.from("generate_series(1, 20000) AS tags(id)").paginate(1, limit: 100, page_limit: 5000).total_pages)
      assert_equal(Float::INFINITY, Tag.from("generate_series(1, 20001) AS tags(id)").paginate(1, limit: 100, page_limit: 5000).total_pages)
      assert_equal(201, Tag.from("generate_series(1, 20001) AS tags(id)").paginate(1, limit: 100, page_limit: 5000, cap_count: 30_000).total_pages)
    end

    should "return an unknown number of pages when counting them takes over a second" do
      tags = Tag.from("(SELECT 1 AS id FROM pg_sleep(1.5)) AS tags")
      assert_equal(Float::INFINITY, tags.paginate(1, limit: 1).load.total_pages)
    end

    should "treat a page that isn't full as the last page when the number of results is unknown" do
      assert_equal(false, Post.paginate(1, limit: 2, search_count: false).is_last_page?)
      assert_equal(false, Post.paginate(2, limit: 2, search_count: false).is_last_page?)
      assert_equal(true, Post.paginate(3, limit: 2, search_count: false).is_last_page?)
      assert_equal(true, Post.paginate(4, limit: 2, search_count: false).is_last_page?)
    end

    should "detect the first and last page correctly" do
      assert_equal(true, Post.paginate(0, limit: 1).is_first_page?)
      assert_equal(true, Post.paginate(1, limit: 1).is_first_page?)
      assert_equal(false, Post.paginate(1, limit: 1).is_last_page?)

      assert_equal(false, Post.paginate(5, limit: 1).is_first_page?)
      assert_equal(true, Post.paginate(5, limit: 1).is_last_page?)
      assert_equal(true, Post.paginate(6, limit: 1).is_last_page?)
    end
  end

  context "the limit" do
    should "use the default limit when the limit is blank" do
      assert_equal(Danbooru.config.posts_per_page, Post.paginate(1, limit: "").records_per_page)
      assert_equal(Danbooru.config.posts_per_page, Post.paginate(1, limit: nil).records_per_page)
    end

    should "be clamped between 1 and max_limit" do
      assert_equal(1, Post.paginate(1, limit: 0).records_per_page)
      assert_equal(3, Post.paginate(1, limit: 5, max_limit: 3).records_per_page)
    end
  end
end
