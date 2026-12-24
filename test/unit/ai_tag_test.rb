require "test_helper"

class AITagTest < ActiveSupport::TestCase
  context "during validation" do
    subject { build(:ai_tag) }

    should validate_inclusion_of(:score).in_range(0..100)
  end

  context "#post_tagged?" do
    should "be false when the asset hasn't been posted" do
      assert_equal(false, create(:ai_tag).post_tagged?)
    end

    should "be true only when the post has the tag" do
      asset = create(:media_asset)
      create(:post, media_asset: asset, tag_string: "touhou")

      assert_equal(true, create(:ai_tag, media_asset: asset, tag: Tag.find_by!(name: "touhou")).post_tagged?)
      assert_equal(false, create(:ai_tag, media_asset: asset, tag: create(:tag, name: "vocaloid")).post_tagged?)
    end

    should "compare rating tags to the post's rating" do
      asset = create(:media_asset)
      create(:post, media_asset: asset, rating: "s")

      assert_equal(true, build(:ai_tag, media_asset: asset, tag: build(:tag, name: "rating:s")).post_tagged?)
      assert_equal(false, build(:ai_tag, media_asset: asset, tag: build(:tag, name: "rating:e")).post_tagged?)
    end
  end

  context "searching" do
    setup do
      @asset1 = create(:media_asset)
      @asset2 = create(:media_asset)
      @tag1 = create(:ai_tag, media_asset: @asset1, score: 90)
      @tag2 = create(:ai_tag, media_asset: @asset2, score: 50)
    end

    should "sort by score" do
      assert_search_equals([@tag1, @tag2], order: "score")
      assert_search_equals([@tag2, @tag1], order: "score_asc")
    end

    should "show the newest media assets first by default" do
      assert_search_equals([@tag2, @tag1])
    end

    should "sort by media asset" do
      assert_search_equals([@tag2, @tag1], order: "media_asset_id")
      assert_search_equals([@tag1, @tag2], order: "media_asset_id_asc")
    end

    should "find tags by whether the asset has been posted" do
      create(:post, media_asset: @asset1)

      assert_search_equals([@tag1], is_posted: "true")
      assert_search_equals([@tag2], is_posted: "false")
    end

    should "find rating tags by the rating's full name" do
      rating = build(:tag, name: "rating:e").tap { it.save!(validate: false) }
      rating_tag = create(:ai_tag, media_asset: @asset1, tag: rating)

      assert_search_equals([rating_tag], tag_name: "rating:Explicit")
    end
  end
end
