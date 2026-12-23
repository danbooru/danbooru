require "test_helper"

class PostSearchExcerptComponentTest < ViewComponent::TestCase
  def render_excerpt(tags, current_user: User.anonymous)
    as(current_user) do
      post_set = PostSets::Post.new(tags, user: current_user)
      render_inline(PostSearchExcerptComponent.new(post_set: post_set, current_user: current_user)) { "results" }
    end
  end

  context "The PostSearchExcerptComponent" do
    should "show the posts first when the search has results" do
      create(:wiki_page, title: "bkub")
      create(:post, tag_string: "bkub")
      render_excerpt("bkub")

      assert_css("#show-posts-link.active")
      assert_css("#show-excerpt-link:not(.active)", text: "Wiki")
      assert_css("#posts:not(.hidden)", text: "results")
      assert_css("#excerpt.hidden")
    end

    should "show the excerpt first when the search has no results" do
      create(:wiki_page, title: "bkub", body: "An artist.")
      render_excerpt("bkub")

      assert_css("#show-posts-link:not(.active)")
      assert_css("#show-excerpt-link.active", text: "Wiki")
      assert_css("#posts.hidden")
      assert_css("#excerpt:not(.hidden)", text: "An artist.")
    end

    should "show the posts when the search has no results and no excerpt" do
      render_excerpt("bkub solo")

      assert_css("#posts:not(.hidden)")
      assert_no_css("#show-excerpt-link")
    end

    should "only show banned artists to approvers" do
      create(:artist, name: "bkub", is_banned: true)
      create(:post, tag_string: "artist:bkub")

      render_excerpt("bkub")
      assert_no_css("#show-excerpt-link")

      render_excerpt("bkub", current_user: create(:approver))
      assert_css("#show-excerpt-link", text: "Artist")
    end
  end
end
