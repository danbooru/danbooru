require "test_helper"

class TagTooltipComponentTest < ViewComponent::TestCase
  include Rails.application.routes.url_helpers

  def render_tooltip(tag, current_user: create(:user))
    render_inline(TagTooltipComponent.new(tag: tag, current_user: current_user))
  end

  context "The TagTooltipComponent" do
    should "not show the embed if it's from a questionable or explicit post" do
      %w[q e].each do |rating|
        tag = create(:tag, name: "tag_#{rating}", post_count: 1)
        create(:wiki_page, title: tag.name, body: "A description.\n\n!post ##{create(:post, rating: rating).id}")

        render_tooltip(tag)
        assert_no_css(".tag-tooltip-embed")
      end
    end

    should "show the embed if it's from a general or sensitive post" do
      %w[g s].each do |rating|
        tag = create(:tag, name: "tag_#{rating}", post_count: 1)
        create(:wiki_page, title: tag.name, body: "A description.\n\n!post ##{create(:post, rating: rating).id}")

        render_tooltip(tag)
        assert_css(".tag-tooltip-embed")
      end
    end

    should "not show the embed for an artist wiki" do
      general_post = create(:post, rating: "g")
      tag = create(:artist_tag, name: "touhou", post_count: 1)
      create(:wiki_page, title: tag.name, body: "A description.\n\n!post ##{general_post.id}")

      render_tooltip(tag)

      assert_css(".tag-tooltip")
      assert_no_css(".tag-tooltip-embed")
    end

    should "show the embed even if the wiki page has no meaningful text" do
      general_post = create(:post, rating: "g")
      tag = create(:tag, name: "touhou", post_count: 1)
      wiki_page = create(:wiki_page, title: tag.name, body: "!post ##{general_post.id}")

      node = render_tooltip(tag)

      assert_css(".tag-tooltip")
      assert_css(".tag-tooltip-embed")
      assert_equal(
        %{<p class="text-muted"> This wiki page has no description.<br> <a rel="nofollow" href="#{edit_wiki_page_path(wiki_page)}">Add one now</a>. </p>},
        node.css(".tag-tooltip-text").inner_html.squish,
      )
    end

    should "show text up to the first header" do
      tag = create(:tag, name: "touhou", post_count: 1)
      create(:wiki_page, title: tag.name, body: "First paragraph.\n\nh4. See Also\n\nSecond paragraph.")

      node = render_tooltip(tag)

      assert_equal("<p>First paragraph.</p>", node.css(".tag-tooltip-text").inner_html.squish)
    end

    should "only show the start of a long wiki page" do
      tag = create(:tag, name: "touhou", post_count: 1)
      create(:wiki_page, title: tag.name, body: "#{"word " * 10_000}\n\n#{"Paragraph.\n\n" * 1_000}")

      node = render_tooltip(tag)

      assert_operator(node.css(".tag-tooltip-text").text.squish.length, :<=, WikiPage::MAX_TOOLTIP_EXCERPT_LENGTH)
      assert_equal(1, node.css(".tag-tooltip-text p").size)
    end

    should "show the no description message if the wiki page has no leading content" do
      tag = create(:tag, name: "touhou", post_count: 1)
      wiki_page = create(:wiki_page, title: tag.name, body: "h4. See Also\n* lmao")

      node = render_tooltip(tag)

      assert_equal(
        %{<p class="text-muted"> This wiki page has no description.<br> <a rel="nofollow" href="#{edit_wiki_page_path(wiki_page)}">Add one now</a>. </p>},
        node.css(".tag-tooltip-text").inner_html.squish,
      )
    end

    should "not show a link to edit a locked wiki page to users who can't edit it" do
      tag = create(:tag, name: "touhou", post_count: 1)
      create(:wiki_page, title: tag.name, body: "h4. See Also", is_locked: true)

      node = render_tooltip(tag)

      assert_equal(%{<p class="text-muted"> This wiki page has no description. </p>}, node.css(".tag-tooltip-text").inner_html.squish)
      assert_no_css(".tag-tooltip-edit")
    end

    should "not show the wiki page of a banned artist to anonymous users" do
      tag = create(:artist_tag, name: "banned_artist", post_count: 1)
      create(:artist, name: tag.name, is_banned: true)
      create(:wiki_page, title: tag.name, body: "A description.")

      node = render_tooltip(tag, current_user: User.anonymous)
      assert_equal(%{<p class="text-muted">Artist.</p>}, node.css(".tag-tooltip-text").inner_html.squish)

      node = render_tooltip(tag, current_user: create(:user))
      assert_equal("<p>A description.</p>", node.css(".tag-tooltip-text").inner_html.squish)
    end

    should "show that the tag is aliased instead of the missing wiki page message" do
      antecedent = create(:tag, name: "tohou", post_count: 1)
      consequent = create(:tag, name: "touhou", post_count: 1)
      create(:tag_alias, antecedent_name: antecedent.name, consequent_name: consequent.name)

      node = render_tooltip(antecedent)

      assert_equal(
        %{<p class="text-muted"> This tag is aliased to <a class="wiki-link tag-type-0 " data-tag-name="#{consequent.name}" href="/wiki_pages/touhou">touhou</a>. </p>},
        node.css(".tag-tooltip-text").inner_html.squish,
      )
    end

    should "list up to three implications, and summarize the rest" do
      tag = create(:tag, name: "touhou", post_count: 1)
      %w[aaa bbb ccc ddd].each { |name| create(:tag_implication, antecedent_name: tag.name, consequent_name: name) }

      node = render_tooltip(tag)

      assert_equal(%w[aaa bbb], node.css(".tag-tooltip-footer a.wiki-link").map(&:text))
      assert_equal("2 more", node.css(".tag-tooltip-footer a:not(.wiki-link)").text)
      assert_equal(tag_implications_path(search: { antecedent_name: tag.name, status: "active", order: "name" }), node.css(".tag-tooltip-footer a:not(.wiki-link)").attr("href").value)
    end

    context "for a wiki page without a tag" do
      should "show the wiki page's title, text up to the first header, and an edit link" do
        wiki_page = create(:wiki_page, title: "help:tagging", body: "How to tag posts.\n\nh4. See also\n\n* [[howto:tag]]")

        node = render_inline(TagTooltipComponent.new(wiki_page:, current_user: create(:user)))

        assert_equal("help:tagging", node.css(".tag-tooltip-name").text)
        assert_equal("<p>How to tag posts.</p>", node.css(".tag-tooltip-text").inner_html.squish)
        assert_css(".tag-tooltip-edit[href='#{edit_wiki_page_path(wiki_page)}']")
        assert_no_css(".tag-tooltip-count")
      end

      should "show the first SFW embed" do
        wiki_page = create(:wiki_page, title: "help:tagging", body: "How to tag posts.\n\n!post ##{create(:post, rating: "e").id}\n\n!post ##{create(:post, rating: "g").id}")

        render_inline(TagTooltipComponent.new(wiki_page:, current_user: create(:user)))

        assert_css(".tag-tooltip-embed", count: 1)
      end

      should "not show an edit link for a locked wiki page to users who can't edit it" do
        wiki_page = create(:wiki_page, title: "help:tagging", body: "h4. See also", is_locked: true)

        node = render_inline(TagTooltipComponent.new(wiki_page:, current_user: create(:user)))

        assert_equal(%{<p class="text-muted"> This wiki page has no description. </p>}, node.css(".tag-tooltip-text").inner_html.squish)
        assert_no_css(".tag-tooltip-edit")
      end
    end
  end
end
