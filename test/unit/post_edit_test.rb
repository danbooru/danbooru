# frozen_string_literal: true

require "test_helper"

class PostEditTest < ActiveSupport::TestCase
  def normalize(tag_string)
    PostEdit.new(nil, "", "", tag_string).normalized_tag_string
  end

  def assert_same_terms(tag_string)
    assert_equal(PostEdit.new(nil, "", "", tag_string).terms, PostEdit.new(nil, "", "", normalize(tag_string)).terms)
  end

  context "PostEdit#normalized_tag_string" do
    should "replace pool names with IDs" do
      pool = as(create(:user)) { create(:pool, name: "Cute_Pool") }

      assert_equal("foo pool:#{pool.id} -bar", normalize("foo pool:cute_pool -bar"))
      assert_equal("-pool:#{pool.id}", normalize("-pool:\"cute pool\""))
      assert_equal("newpool:#{pool.id}", normalize("newpool:Cute_Pool"))
      assert_equal("pool:#{pool.id}", normalize("pool:#{pool.id}"))
    end

    should "not change pools that don't exist" do
      assert_equal("newpool:New_Pool pool:missing", normalize("newpool:\"New Pool\" pool:missing"))
    end

    should "keep the same tags and metatags" do
      assert_same_terms("foo -bar --baz - re:zero char:chen -char:chen parent:none rating:g")
      assert_same_terms('source:"some \"quoted\" source" foo')
      assert_same_terms('source:"\'quoted\'" foo')
      assert_same_terms('source:"C:\\\\dir\\\\" foo')
      assert_same_terms('source:"" foo')
      assert_same_terms('pool:"unclosed foo')
    end
  end
end
