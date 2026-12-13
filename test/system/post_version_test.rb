require "application_system_test_case"

class PostVersionSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "Post versions" do
    setup do
      @user = create(:builder_user)

      as @user do
        @post = create(:post, tag_string: "tagme")
        travel 2.hours
        @post.update!(tag_string: "touhou")
        travel 2.hours
        @post.update!(tag_string: "touhou bkub")
        travel 2.hours
      end

      fast_signin @user
      visit post_versions_path(search: { post_id: @post.id })
    end

    context "clicking the revert link" do
      should "show an error if the old version is invalid" do
        version = @post.versions.first
        version.update_columns(source: "x" * 1201)

        find("a[href='#{revert_post_path(@post, version_id: version.id)}']", visible: :all).click
        assert_notice "Source is too long (maximum is 1200 characters)"

        assert_equal("bkub touhou", @post.reload.tag_string)
      end
    end

    context "clicking the undo selected button" do
      should "only show the button and its divider when versions are selected" do
        assert_no_selector "#subnav-menu", text: "|"
        assert_no_link "subnav-undo-selected"

        check id: "post-version-select-all-checkbox"
        assert_selector "#subnav-menu", text: "|"
        assert_link "subnav-undo-selected"

        uncheck id: "post-version-select-all-checkbox"
        assert_no_selector "#subnav-menu", text: "|"
        assert_no_link "subnav-undo-selected"
      end

      should "undo all selected post versions" do
        check id: "post-version-select-all-checkbox"
        undoable_count = all("td .post-version-select-checkbox:not(:disabled)").size
        assert all("td .post-version-select-checkbox:not(:disabled)").all?(&:checked?)

        click_link "subnav-undo-selected"
        assert_notice "#{undoable_count}/#{undoable_count} changes undone."

        assert_equal("tagme", @post.reload.tag_string)
      end
    end
  end
end
