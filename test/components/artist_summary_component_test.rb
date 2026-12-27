require "test_helper"

class ArtistSummaryComponentTest < ViewComponent::TestCase
  def render_summary(artist, current_user: User.anonymous)
    as(current_user) do
      render_inline(ArtistSummaryComponent.new(artist: artist, current_user: current_user))
    end
  end

  def search_params(link_text)
    Rack::Utils.parse_nested_query(URI(page.find_link(link_text, exact: true)[:href]).query)["search"]
  end

  context "The ArtistSummaryComponent" do
    setup do
      @user = create(:user)
    end

    should "show the artist's name, post count, and URLs" do
      artist = create(:artist, name: "bkub_okawa", url_string: "https://example.com/bkub\n-https://example.com/old")
      create(:post, tag_string: "bkub_okawa")
      render_summary(artist.reload)

      assert_css("a.heading[href='/posts?tags=bkub_okawa']", text: "bkub okawa")
      assert_css(".post-count", text: "1")
      assert_css("h6", text: "URLs")
      assert_css("a:not(.inactive-artist-url)", text: "https://example.com/bkub")
      assert_css("a.inactive-artist-url", count: 1, text: "https://example.com/old")
      assert_css("a.heading.tag-type-1")
      assert_no_css(".banned-artist-label")
      assert_no_css(".deleted-artist-label")
    end

    should "show the other names, group, and members, linking each to an artist search" do
      group = create(:artist, name: "circle", other_names: ["サークル"])
      member = create(:artist, name: "member", group_name: "circle")

      render_summary(group)
      assert_css("strong", text: "Members")
      assert_css("a.artist-other-name[rel=nofollow]", text: "サークル")
      assert_equal({ "any_name_matches" => "サークル" }, search_params("サークル"))
      assert_equal({ "name" => "member" }, search_params("member"))

      render_summary(member)
      assert_css("strong", text: "Group")
      assert_equal({ "group_name" => "circle" }, search_params("circle"))
    end

    should "list active URLs before inactive ones, with an icon linking to each" do
      render_summary(create(:artist, url_string: "-https://example.com/a\nhttps://example.com/b"))

      assert_equal(["https://example.com/b", "https://example.com/b", "https://example.com/a", "https://example.com/a"], page.all("li a").pluck(:href))
      assert_css("li a[href='https://example.com/b'] svg")
      assert_css("li a[rel='external noreferrer nofollow']", count: 4)

      render_summary(create(:artist, url_string: "https://www.pixiv.net/users/32777"))
      assert_css("li a[href='https://www.pixiv.net/users/32777'] img[src*='pixiv']")
    end

    should "not show headings for details the artist doesn't have" do
      render_summary(create(:artist))

      assert_no_css("h6", text: "URLs")
      assert_no_css("strong", text: "Group")
      assert_no_css("strong", text: "Members")
      assert_no_css("a.artist-other-name")
    end

    should "show the edit artist link without the edit wiki link when there's no wiki" do
      render_summary(create(:artist), current_user: @user)

      assert_css("#view-artist-link")
      assert_no_css("#view-wiki-link")
    end

    should "escape hostile names, URLs, and wiki text" do
      name = %q{m&m_(100%)#1'"<b>}
      other_name = '"><script>x</script>&a=1#%'
      group_name = 'a&b=c#d%"<i>'
      artist = create(:artist, name: name, other_names: [other_name], group_name: group_name, url_string: 'https://example.com/"><img>')
      as(@user) { create(:wiki_page, title: name, body: "<script>x</script>") }
      render_summary(artist, current_user: @user)

      assert_css("a.heading", text: %q{m&m (100%)#1'"<b>})
      assert_css("a.heading[href='#{Rails.application.routes.url_helpers.posts_path(tags: name)}']")
      assert_equal(name, CGI.unescapeURIComponent(page.find("#view-wiki-link")[:href][%r{\A/wiki_pages/(.*)/edit\z}, 1]))
      assert_equal({ "any_name_matches" => other_name }, search_params(other_name))
      assert_equal({ "group_name" => group_name }, search_params(group_name))
      assert_css(".artist-wiki", text: "<script>x</script>")
      assert_css("li a[href^='https://example.com/']", count: 2)
      assert_no_css("script, img, b, i", visible: :all)
    end

    should "show the artist's wiki and the edit links to anonymous users" do
      artist = create(:artist, name: "bkub")
      as(@user) { create(:wiki_page, title: "bkub", body: "A [b]comic[/b] artist.") }
      render_summary(artist)

      assert_css(".artist-wiki", text: "A comic artist.")
      assert_css(".artist-wiki strong", text: "comic")
      assert_css("#view-wiki-link[href='/wiki_pages/bkub/edit']", text: "Edit wiki")
      assert_css("#view-artist-link[href='/artists/#{artist.id}/edit']")
    end

    should "not show a deleted wiki" do
      artist = create(:artist, name: "bkub")
      as(@user) { create(:wiki_page, title: "bkub", is_deleted: true) }
      render_summary(artist, current_user: @user)

      assert_no_css(".artist-wiki")
      assert_no_css("#view-wiki-link")
    end

    should "label deleted artists" do
      render_summary(create(:artist, is_deleted: true))

      assert_css(".deleted-artist-label", text: "DELETED")
    end

    should "hide a banned artist from users who can't view it" do
      artist = create(:artist, is_banned: true, url_string: "https://example.com/bkub", other_names: ["secret_name"])
      as(@user) { create(:tag_alias, antecedent_name: "old_secret", consequent_name: artist.name, status: "active") }
      render_summary(artist)

      assert_css(".banned-artist-label", text: "BANNED")
      assert_text("This page has been removed because of a takedown request.")
      assert_no_text("secret_name")
      assert_no_text("old_secret")
      assert_no_text("https://example.com/bkub")
    end

    should "show a banned artist to users who can view it" do
      artist = create(:artist, is_banned: true, other_names: ["secret_name"])
      render_summary(artist, current_user: @user)

      assert_css(".banned-artist-label", text: "BANNED")
      assert_css("a.artist-other-name", text: "secret_name")
    end

    should "offer to create a missing artist entry" do
      render_summary(Artist.new(name: "nobody"))

      assert_text("This artist entry does not exist.")
      assert_css("a[href='/artists/new?artist%5Bname%5D=nobody'][rel=nofollow]", text: "Create new artist entry")
    end

    should "escape a hostile name that doesn't have an artist entry" do
      name = %q{<script>x</script>&a=1#%"'}
      render_summary(Artist.new(name: name), current_user: @user)

      assert_css("a.heading", text: name)
      assert_css("a.heading[href=\"#{Rails.application.routes.url_helpers.posts_path(tags: name)}\"]")
      assert_equal(name, Rack::Utils.parse_nested_query(URI(page.find_link("Create new artist entry")[:href]).query).dig("artist", "name"))
      assert_no_css("script", visible: :all)
    end

    should "show the tag relationships, even without an artist entry" do
      create(:artist_tag, name: "new_name")
      as(@user) { create(:tag_alias, antecedent_name: "old_name", consequent_name: "new_name", status: "active") }
      render_summary(Artist.new(name: "new_name"))

      assert_css(".fineprint", text: /The following tags are aliased to this tag:\s+old_name/)
    end
  end
end
