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

    should "show the artist summary for an artist search" do
      create(:artist, name: "bkub")
      render_excerpt("bkub")

      assert_css("#show-excerpt-link", text: "Artist")
      assert_css("#excerpt a.heading", text: "bkub")
    end

    should "only add the artist edit shortcut for users who can edit the artist" do
      artist = create(:artist, name: "bkub")

      render_excerpt("bkub", current_user: create(:user))
      assert_css("#excerpt a[data-shortcut=e][href='/artists/#{artist.id}/edit']", visible: :all)

      render_excerpt("bkub")
      assert_no_css("#excerpt a[data-shortcut=e]", visible: :all)
    end

    should "link to a deleted artist entry instead of showing its summary or wiki" do
      artist = create(:artist, name: "bkub", is_deleted: true)
      create(:post, tag_string: "artist:bkub")
      as(create(:user)) { create(:wiki_page, title: "bkub") }
      render_excerpt("bkub")

      assert_css("#show-excerpt-link", text: "Artist")
      assert_css("#excerpt p", text: "The artist entry for bkub was deleted.")
      assert_css("#excerpt a[href='/artists/#{artist.id}']", text: "View deleted artist entry")
      assert_no_css("#excerpt a.heading")
      assert_no_css("a", text: "Create new artist entry")
    end

    should "escape the name of a missing artist" do
      create(:tag, name: %q{<b>x&%#"'}, category: Tag.categories.artist, post_count: 1)

      render_excerpt(%q{<b>x&%#"'}, current_user: create(:user))
      assert_css("#excerpt a", text: %q{<b>x&%#"'}, count: 1)
      assert_equal(%q{<b>x&%#"'}, Rack::Utils.parse_nested_query(URI(page.find_link("Create new artist entry")[:href]).query).dig("artist", "name"))
      assert_no_css("b")
    end

    should "link to the new artist page for a missing artist" do
      create(:post, tag_string: "artist:bkub")
      render_excerpt("bkub")

      assert_css("#show-excerpt-link", text: "Artist")
      assert_css("#excerpt a[href='/artists/new?artist%5Bname%5D=bkub'][rel=nofollow]", text: "bkub")
      assert_css("#excerpt a[href='/artists/new?artist%5Bname%5D=bkub'][rel=nofollow]", text: "Create new artist entry")
    end

    should "only show banned artists to approvers" do
      create(:artist, name: "bkub", is_banned: true)
      create(:post, tag_string: "artist:bkub")

      render_excerpt("bkub")
      assert_no_css("#show-excerpt-link")

      render_excerpt("bkub", current_user: create(:approver))
      assert_css("#show-excerpt-link", text: "Artist")
      assert_css("#excerpt a.heading", text: "bkub")
    end
  end
end
