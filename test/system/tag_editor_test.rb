require "application_system_test_case"

class TagEditorSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "The tag editor" do
    setup do
      create(:tag, name: "solo", post_count: 1)
      @user = create(:gold_user, favorite_tags: "solo", blacklisted_tags: "", created_at: 1.month.ago)
      fast_signin @user
    end

    context "on the post page" do
      setup do
        @post = create(:post, tag_string: "1girl touhou", source: "")
        visit post_path(@post)
        find("#post-edit-link").click
      end

      should "count the tags as they're typed" do
        assert_selector ".tag-count", exact_text: "2 / 20 tags"

        fill_in "post_tag_string", with: "1girl touhou 1GIRL solo "
        assert_selector ".tag-count", exact_text: "3 / 20 tags"
      end

      should "count the tags picked from autocomplete" do
        autocomplete("#post_tag_string", "1girl 1gir")
        assert_selector ".tag-count", exact_text: "2 / 20 tags"

        find("ul.ui-autocomplete li[data-autocomplete-value='1girl']").click
        assert_selector ".tag-count", exact_text: "1 / 20 tags"
      end

      should "count the tags in the edit dialog" do
        find("#open-edit-dialog").click
        fill_in "post_tag_string", with: "1girl touhou solo "

        assert_selector "#edit-dialog .tag-count", exact_text: "3 / 20 tags"
      end

      should "count the tags added from the related tags" do
        find("#related-tags-container .frequent-related-tags-column a[data-tag-name='solo']").click

        assert_selector ".tag-count", exact_text: "3 / 20 tags"
      end
    end

    context "in the post index quick edit form" do
      should "count the tags of the post being edited" do
        post1 = create(:post, tag_string: "1girl", source: "")
        post2 = create(:post, tag_string: "1girl touhou solo", source: "")
        visit posts_path
        select "Edit", from: "mode"

        within(post_selector(post1)) { find(".post-preview-link").click }
        assert_selector "#quick-edit-form .tag-count", exact_text: "1 / 20 tags"

        within(post_selector(post2)) { find(".post-preview-link").click }
        assert_selector "#quick-edit-form .tag-count", exact_text: "3 / 20 tags"
      end
    end
  end
end
