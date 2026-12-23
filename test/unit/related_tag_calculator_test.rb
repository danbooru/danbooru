require "test_helper"

class RelatedTagCalculatorTest < ActiveSupport::TestCase
  def frequent_tags_for_search(tag_search, user = CurrentUser.user, **options)
    post_query = PostQuery.normalize(tag_search, current_user: user)
    RelatedTagCalculator.new(post_query, **options).frequent_tags_for_search.map(&:name)
  end

  def similar_tags_for_search(tag_search, user = CurrentUser.user, **options)
    post_query = PostQuery.normalize(tag_search, current_user: user)
    RelatedTagCalculator.new(post_query, **options).similar_tags_for_search.map(&:name)
  end

  setup do
    @user = create(:user)
  end

  context "RelatedTagCalculator" do
    context "#frequent_tags_for_post_array" do
      should "calculate the most frequent tags for a set of posts" do
        create(:post, tag_string: "aaa bbb ccc ddd")
        create(:post, tag_string: "aaa bbb ccc")
        create(:post, tag_string: "aaa bbb")
        posts = Post.user_tag_match("aaa", @user)

        assert_equal(%w[aaa bbb ccc ddd], RelatedTagCalculator.frequent_tags_for_post_array(posts).map(&:name))
      end

      should "break ties by name and return at most max_tags tags" do
        create(:post, tag_string: "zzz yyy xxx www")
        create(:post, tag_string: "zzz yyy xxx")
        create(:post, tag_string: "zzz xxx vvv")
        posts = Post.user_tag_match("zzz", @user)

        assert_equal(%w[xxx zzz yyy vvv www], RelatedTagCalculator.frequent_tags_for_post_array(posts).map(&:name))
        assert_equal(%w[xxx zzz yyy], RelatedTagCalculator.frequent_tags_for_post_array(posts, max_tags: 3).map(&:name))
        assert_equal([], RelatedTagCalculator.frequent_tags_for_post_array([]))
      end
    end

    context "#frequent_tags_for_search" do
      should "calculate the most frequent tags for a single tag search" do
        create(:post, tag_string: "aaa bbb ccc ddd")
        create(:post, tag_string: "aaa bbb ccc")
        create(:post, tag_string: "aaa bbb")

        assert_equal(%w[aaa bbb ccc ddd], frequent_tags_for_search("aaa", @user))
      end

      should "calculate the most frequent tags for a multiple tag search" do
        create(:post, tag_string: "aaa bbb ccc")
        create(:post, tag_string: "aaa bbb ccc ddd")
        create(:post, tag_string: "aaa eee fff")

        assert_equal(%w[aaa bbb ccc ddd], frequent_tags_for_search("aaa bbb", @user))
      end

      should "calculate the most frequent tags with a category constraint" do
        as(@user) { create(:post, tag_string: "aaa bbb art:ccc copy:ddd") }
        create(:post, tag_string: "aaa bbb ccc")
        create(:post, tag_string: "aaa bbb")

        assert_equal(%w[aaa bbb], frequent_tags_for_search("aaa", @user, categories: [Tag.categories.general]))
        assert_equal(%w[ccc], frequent_tags_for_search("aaa", @user, categories: [Tag.categories.artist]))
      end
    end

    context "#similar_tags_for_search" do
      should "calculate the similar tags when the search's count is lower than the sample size" do
        create(:post, tag_string: "aaa bbb")
        create(:post, tag_string: "aaa ccc")
        create(:post, tag_string: "aaa bbb")
        PostQuery.any_instance.stubs(:fast_count).returns(0)

        assert_equal(%w[aaa bbb ccc], similar_tags_for_search("aaa", @user))

        PostQuery.any_instance.stubs(:fast_count).returns(1)

        assert_equal(%w[aaa bbb ccc], similar_tags_for_search("aaa", @user))
      end

      should "calculate the most similar tags for a search" do
        create(:post, tag_string: "1girl solo", rating: "s", score: 1)
        create(:post, tag_string: "1girl solo", rating: "q", score: 2)
        create(:post, tag_string: "1girl 1boy", rating: "q", score: 2)

        assert_equal(%w[1girl solo 1boy], similar_tags_for_search("1girl", @user))
        assert_equal(%w[1girl 1boy solo], similar_tags_for_search("score:2", @user))
        assert_equal(%w[solo 1girl], similar_tags_for_search("solo", @user))
      end

      should "calculate the similar tags for an aliased tag" do
        create(:tag_alias, antecedent_name: "rabbit", consequent_name: "bunny")
        create(:post, tag_string: "bunny dog")
        create(:post, tag_string: "bunny cat")

        assert_equal(%w[bunny dog cat], similar_tags_for_search("rabbit", @user))
      end
    end

    context "#cached_similar_tags_for_search" do
      should "not show other users the tags of a user's private favorites" do
        user = create(:user, enable_private_favorites: true)
        as(user) { create(:post, tag_string: "aaa fav:#{user.name}") }

        owner_query = PostQuery.normalize("fav:#{user.name}", current_user: user)
        other_query = PostQuery.normalize("fav:#{user.name}", current_user: @user)

        assert_equal(%w[aaa], RelatedTagCalculator.new(owner_query).cached_similar_tags_for_search(10).map(&:name))
        assert_equal([], RelatedTagCalculator.new(other_query).cached_similar_tags_for_search(10).map(&:name))
      end
    end
  end
end
