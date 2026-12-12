require "application_system_test_case"

class TagTooltipSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "Tag tooltips" do
    setup do
      BetaFeature.stubs(:release_stage).returns("testbooru")
      set_beta_feature("tag_tooltips", true)

      @tag = create(:tag, name: "touhou", category: Tag.categories.copyright, post_count: 1)
      create(:wiki_page, title: @tag.name, body: "Touhou is a series of games.")
      @post = create(:post, tag_string: @tag.name)
    end

    context "in the Beta tab of the settings" do
      should "show an error when turning on tag tooltips if post tooltips are disabled" do
        set_beta_feature("tag_tooltips", false)
        user = create(:user, disable_post_tooltips: true)

        fast_signin user
        visit edit_user_path(user)
        find("a.beta-tab").click
        find("input[data-beta-feature='tag_tooltips']").click

        assert_selector "#notice", text: %{Tag tooltips won't be shown because "Disable post tooltips" is turned on in your settings.}
      end
    end

    context "on a [[tag]] dtext link" do
      should "show the tooltip" do
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[touhou]]") }

        visit comment_path(comment)
        find(".dtext-wiki-link", text: "touhou").hover
        assert_selector ".tag-tooltip"
      end

      should "not show the tooltip when the beta feature is disabled" do
        set_beta_feature("tag_tooltips", false)
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[touhou]]") }

        visit comment_path(comment)
        find(".dtext-wiki-link", text: "touhou").hover
        assert_equal(false, page.evaluate_script("'_tippy' in document.querySelector('.dtext-wiki-link')"))
      end
    end

    context "on a [[tag]] dtext link to a wikiless tag" do
      should "remove the native title tooltip" do
        create(:tag, name: "no_wiki", post_count: 1)
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[no_wiki]]") }

        visit comment_path(comment)
        assert_selector ".dtext-wiki-link[title='This wiki page does not exist']", text: "no_wiki"

        find(".dtext-wiki-link", text: "no_wiki").hover
        assert_selector ".tag-tooltip"
        assert_no_selector ".dtext-wiki-link[title]", text: "no_wiki"

        find("#page-footer").hover
        assert_no_selector ".tag-tooltip"
        assert_selector ".dtext-wiki-link[title='This wiki page does not exist']", text: "no_wiki"
      end

      should "keep the native title tooltip if the mouse leaves before the tooltip is shown" do
        create(:tag, name: "no_wiki", post_count: 1)
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[no_wiki]]") }

        visit comment_path(comment)
        find(".dtext-wiki-link", text: "no_wiki").hover
        find("#page-footer").hover

        assert_no_selector ".tag-tooltip"
        assert_selector ".dtext-wiki-link[title='This wiki page does not exist']", text: "no_wiki"
      end

      should "show an error with the escaped tag name if the tooltip fails to load" do
        tag = create(:tag, name: "<i>broken</i>", post_count: 1)
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[<i>broken</i>]]") }

        visit comment_path(comment)
        link = find(".dtext-wiki-link", text: "<i>broken</i>")
        tag.destroy!
        link.hover

        assert_selector "#notice", text: "Error displaying tooltip for <i>broken</i>"
      end
    end

    context "on a [[wiki]] dtext link to a wiki without a tag" do
      should "show the wiki page tooltip" do
        create(:wiki_page, title: "help:tagging", body: "How to tag posts.")
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[help:tagging]]") }

        visit comment_path(comment)
        find(".dtext-wiki-link", text: "help:tagging").hover

        assert_selector ".tag-tooltip .tag-tooltip-text", text: "How to tag posts."
      end
    end

    context "on a [[tag]] dtext link to a tag with a slash in its name" do
      should "show the tooltip" do
        create(:tag, name: "fate/stay_night", post_count: 1)
        create(:wiki_page, title: "fate/stay_night", body: "A visual novel.")
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[fate/stay_night]]") }

        visit comment_path(comment)
        find(".dtext-wiki-link", text: "fate/stay_night").hover
        assert_selector ".tag-tooltip-text", text: "A visual novel."
      end
    end

    context "on a [[tag]] dtext link to a tag with a numeric name" do
      should "show the tooltip" do
        create(:tag, name: "2000", post_count: 1)
        create(:wiki_page, title: "2000", body: "The year 2000.")
        user = create(:user, created_at: 1.month.ago)
        comment = as(user) { create(:comment, post: @post, body: "[[2000]]") }

        visit comment_path(comment)
        find(".dtext-wiki-link", text: "2000").hover
        assert_selector ".tag-tooltip-text", text: "The year 2000."
      end
    end

    context "on a post's tag list" do
      should "show the tooltip" do
        visit post_path(@post)

        find("#tag-list .search-tag", text: "touhou").hover
        assert_selector ".tag-tooltip-text", text: "Touhou is a series of games."
      end
    end

    context "on the post index's tag list" do
      should "show the tooltip" do
        visit posts_path

        find(".search-tag-list .search-tag", text: "touhou").hover
        assert_selector ".tag-tooltip-text", text: "Touhou is a series of games."
      end
    end

    context "on the tag index" do
      should "show the tooltip" do
        visit tags_path

        find("#c-tags a.tag-type-#{Tag.categories.copyright}:not(.wiki-link)", text: "touhou").hover
        assert_selector ".tag-tooltip-text", text: "Touhou is a series of games."
      end
    end

    context "on the tag alias list" do
      should "show the tooltip" do
        create(:tag_alias, antecedent_name: "old_touhou", consequent_name: "touhou")
        visit tag_aliases_path

        find("#c-tag-aliases a", text: /\Atouhou\z/).hover
        assert_selector ".tag-tooltip-text", text: "Touhou is a series of games."
      end
    end

    context "on a wiki page's alias and implication list" do
      setup do
        create(:tag, name: "aliased_tag", post_count: 1)
        create(:tag, name: "implicating_tag", post_count: 1)
        create(:tag_alias, antecedent_name: "old_touhou", consequent_name: "touhou")
        create(:tag_implication, antecedent_name: "implicating_tag", consequent_name: "touhou")
      end

      should "show the tooltip for aliased & implied tags" do
        visit wiki_page_path("touhou")

        find(".fineprint a.wiki-link", text: "old_touhou").hover
        assert_selector ".tag-tooltip"

        find(".fineprint a.wiki-link", text: "implicating_tag").hover
        assert_selector ".tag-tooltip"
      end
    end
  end
end
