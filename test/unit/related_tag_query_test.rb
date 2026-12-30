require "test_helper"

class RelatedTagQueryTest < ActiveSupport::TestCase
  context "a related tag query without a category constraint" do
    setup do
      create(:post, tag_string: "aaa bbb")
      create(:post, tag_string: "aaa bbb ccc")
    end

    context "for a tag that already exists" do
      setup do
        @query = RelatedTagQuery.new(query: "aaa")
      end

      should "return the tags on its posts, most frequent first" do
        assert_equal(["aaa", "bbb", "ccc"], @query.related_tags.map(&:name))
      end
    end

    context "for a tag that doesn't exist" do
      setup do
        @query = RelatedTagQuery.new(query: "zzz")
      end

      should "return no tags" do
        assert_equal(true, @query.related_tags.empty?)
      end
    end

    context "for an aliased tag" do
      setup do
        create(:tag, name: "foo", post_count: 42)
        @ta = create(:tag_alias, antecedent_name: "xyz", consequent_name: "aaa")
        @wp = create(:wiki_page, title: "aaa", body: "blah [[foo|blah]] [[FOO]] [[does not exist]] blah")
        @query = RelatedTagQuery.new(query: "xyz")
      end

      should "take wiki tags from the consequent's wiki" do
        assert_equal(%w[foo], @query.wiki_page_tags.pluck(:name))
      end

      should "take related tags from the consequent tag" do
        assert_equal(%w[aaa bbb ccc], @query.related_tags.map(&:name))
      end
    end

    context "for a pattern search" do
      setup do
        @query = RelatedTagQuery.new(query: "a*")
      end

      should "return the tags on every matching post" do
        assert_equal(%w[aaa bbb ccc], @query.related_tags.map(&:name))
      end
    end

    context "for a tag with a wiki page" do
      setup do
        @wiki_page = create(:wiki_page, title: "aaa", body: "[[bbb]] [[ccc]]")
        @query = RelatedTagQuery.new(query: "aaa")
      end

      should "find any tags embedded in the wiki page" do
        assert_equal(["bbb", "ccc"], @query.wiki_page_tags.pluck(:name))
      end

      should "not find the tags in the wiki page of an excluded tag" do
        assert_equal([], RelatedTagQuery.new(query: "-aaa").wiki_page_tags.pluck(:name))
      end

      should "return the tags in the same order as given by the wiki" do
        create(:wiki_page, title: "wiki", body: "[[ccc]] [[bbb]] [[ccc]] [[bbb]] [[aaa]]")

        query = RelatedTagQuery.new(query: "wiki")
        assert_equal(%w[ccc bbb aaa], query.wiki_page_tags.pluck(:name))
      end

      should "return aliased tags" do
        create(:tag, name: "cat", post_count: 42)
        create(:tag_alias, antecedent_name: "kitten", consequent_name: "cat", status: "active")
        create(:wiki_page, title: "wiki", body: "[[kitten]]")

        query = RelatedTagQuery.new(query: "wiki")
        assert_equal(%w[cat], query.wiki_page_tags.pluck(:name))
      end

      should "not return deprecated tags" do
        create(:tag, name: "old_tag", is_deprecated: true)
        create(:wiki_page, title: "wiki", body: "[[old_tag]] [[bbb]]")

        assert_equal(%w[bbb], RelatedTagQuery.new(query: "wiki").wiki_page_tags.pluck(:name))
      end

      should "not return general tags for characters" do
        create(:character_tag, name: "miku")
        create(:copyright_tag, name: "vocaloid", post_count: 1)
        create(:wiki_page, title: "miku", body: "[[bbb]] [[vocaloid]]")

        assert_equal(%w[vocaloid], RelatedTagQuery.new(query: "miku").wiki_page_tags.pluck(:name))
      end
    end
  end

  context "a related tag query with a category constraint" do
    setup do
      create(:post, tag_string: "aaa bbb")
      create(:post, tag_string: "aaa art:ccc")
      create(:post, tag_string: "aaa copy:ddd")
      @query = RelatedTagQuery.new(query: "aaa", categories: ["artist"])
    end

    should "find the related tags" do
      assert_equal(["ccc"], @query.related_tags.map(&:name))
    end
  end

  context "the order and limit params" do
    setup do
      create(:tag, name: "bbb", post_count: 97)
      create(:tag, name: "ccc", post_count: 4)
      create(:post, tag_string: "aaa bbb ccc ddd")
      create(:post, tag_string: "aaa bbb ccc")
      create(:post, tag_string: "aaa bbb")
    end

    should "order tags by frequency by default" do
      assert_equal(%w[bbb aaa ccc ddd], RelatedTagQuery.new(query: "aaa").related_tags.map(&:name))
      assert_equal(%w[bbb aaa ccc ddd], RelatedTagQuery.new(query: "aaa", order: "unknown").related_tags.map(&:name))
    end

    should "order tags by the given measure of similarity" do
      assert_equal(%w[aaa ddd ccc bbb], RelatedTagQuery.new(query: "aaa", order: "Cosine").related_tags.map(&:name))
      assert_equal(%w[aaa ddd ccc bbb], RelatedTagQuery.new(query: "aaa", order: "jaccard").related_tags.map(&:name))
      assert_equal(%w[bbb aaa ddd ccc], RelatedTagQuery.new(query: "aaa", order: "overlap").related_tags.map(&:name))
    end

    should "limit the number of tags" do
      assert_equal(%w[bbb aaa], RelatedTagQuery.new(query: "aaa", limit: 2).related_tags.map(&:name))
      assert_equal(100, RelatedTagQuery.new(query: "aaa").limit)
      assert_equal(1000, RelatedTagQuery.new(query: "aaa", limit: 5000).limit)
    end
  end

  context "#frequent_tags and #similar_tags" do
    setup do
      %w[char1 char2 char3 char4 char5].each { |name| create(:character_tag, name: name) }
      create(:copyright_tag, name: "copy")
      create(:artist_tag, name: "artist1")
      create(:post, tag_string: "artist1 aaa bbb ccc ddd eee char1 char2 char3 char4 char5 copy")
      @query = RelatedTagQuery.new(query: "artist1")
    end

    should "return tags in all categories by default" do
      assert_equal(12, @query.frequent_tags.size)
      assert_includes(@query.frequent_tags.map(&:name), "char5")
    end

    should "only return tags in the given categories, ordered by category" do
      categories = [Tag.categories.copyright, Tag.categories.character]

      assert_equal(%w[copy char1 char2 char3 char4 char5], @query.frequent_tags(categories:).map(&:name))
      assert_equal({ Tag.categories.character => 4, Tag.categories.copyright => 1 }, @query.similar_tags(categories:).map(&:category).tally)
      assert_equal(categories, @query.similar_tags(categories:, category_top_n: 1).map(&:category))
    end

    should "not limit the number of similar general tags" do
      assert_equal(%w[aaa bbb ccc ddd eee], @query.similar_tags(categories: [Tag.categories.general], category_top_n: 1).map(&:name).sort)
    end
  end

  context "#ai_tags" do
    should "return the asset's tags by category and score, without deprecated and empty tags" do
      asset = create(:media_asset)
      create(:ai_tag, media_asset: asset, score: 50, tag: create(:tag, name: "solo", post_count: 1))
      create(:ai_tag, media_asset: asset, score: 90, tag: create(:tag, name: "1girl", post_count: 1))
      create(:ai_tag, media_asset: asset, score: 10, tag: create(:tag, name: "touhou", post_count: 1, category: Tag.categories.copyright))
      create(:ai_tag, media_asset: asset, score: 99, tag: create(:tag, name: "unused", post_count: 0))
      create(:ai_tag, media_asset: asset, score: 99, tag: create(:tag, name: "tagme", post_count: 1, is_deprecated: true))

      assert_equal(%w[touhou 1girl solo], RelatedTagQuery.new(query: "", media_asset: asset).ai_tags.map(&:name))
      assert_equal(%w[touhou], RelatedTagQuery.new(query: "", media_asset: asset, limit: 1).ai_tags.map(&:name))
      assert_empty(RelatedTagQuery.new(query: "").ai_tags)
    end
  end

  context "#recent_tags" do
    should "return the tags the user added most often in the last hour" do
      user = create(:user)
      post = as(create(:user)) { create(:post) }
      create(:tag, name: "aaa", post_count: 1)
      create(:tag, name: "bbb", post_count: 1)
      create(:tag, name: "old", post_count: 1)
      create(:tag, name: "other", post_count: 1)
      as(user) { create(:post_version, post:, added_tags: %w[aaa bbb rating:g empty]) }
      as(user) { create(:post_version, post:, added_tags: %w[bbb source:foo]) }
      as(user) { create(:post_version, post:, added_tags: %w[old], updated_at: 2.hours.ago) }
      as(create(:user)) { create(:post_version, post:, added_tags: %w[other]) }

      assert_equal(%w[bbb aaa], RelatedTagQuery.new(query: "", user:).recent_tags.map(&:name))
      assert_equal(%w[bbb], RelatedTagQuery.new(query: "", user:).recent_tags(max_tags: 1).map(&:name))
    end
  end

  context "#favorite_tags" do
    should "return the user's favorite tags in order, without deprecated and empty tags" do
      create(:tag, name: "aaa", post_count: 1)
      create(:tag, name: "bbb", post_count: 1)
      create(:tag, name: "ccc", post_count: 1, is_deprecated: true)
      create(:tag_alias, antecedent_name: "xyz", consequent_name: "aaa")
      user = create(:user, favorite_tags: "bbb ccc rating:g xyz doesnotexist")

      assert_equal(%w[bbb rating:g aaa], RelatedTagQuery.new(query: "", user:).favorite_tags.map(&:name))
      assert_equal([], RelatedTagQuery.new(query: "").favorite_tags)
    end
  end

  context "the search_sample_size param" do
    should "default to 5000" do
      assert_equal(5000, RelatedTagQuery.new(query: "aaa").search_sample_size)
    end

    should "be capped at 10,000 for anonymous users and members" do
      assert_equal(10_000, RelatedTagQuery.new(query: "aaa", search_sample_size: 100_000).search_sample_size)
      assert_equal(10_000, RelatedTagQuery.new(query: "aaa", search_sample_size: 100_000, user: create(:member_user)).search_sample_size)
    end

    should "be capped at 100,000 for Builder users and above" do
      assert_equal(100_000, RelatedTagQuery.new(query: "aaa", search_sample_size: 1_000_000, user: create(:builder_user)).search_sample_size)
    end

    should "be capped at the limit set by the policy" do
      RelatedTagQueryPolicy.any_instance.stubs(:max_search_sample_size).returns(42)

      assert_equal(42, RelatedTagQuery.new(query: "aaa", search_sample_size: 100).search_sample_size)
    end
  end

  context "the tag limit" do
    should "raise an error if the query has more tags than the user is allowed to search for" do
      assert_raises(PostQuery::TagLimitError) { RelatedTagQuery.new(query: "aaa bbb ccc ddd", user: create(:user)) }
    end

    should "allow queries within the user's tag limit" do
      assert_nothing_raised { RelatedTagQuery.new(query: "aaa bbb ccc", user: create(:user)) }
      assert_nothing_raised { RelatedTagQuery.new(query: "aaa bbb ccc ddd", user: create(:platinum_user)) }
    end
  end
end
