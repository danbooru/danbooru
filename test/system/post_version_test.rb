require "application_system_test_case"

class PostVersionSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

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

      should "stop and show an error when undoing a version fails" do
        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/post_versions/#{@post.versions.last.id}/undo.json", ->(route, _request) { route.fulfill(status: 403, contentType: "application/json", body: { message: "<b>Access denied</b>" }.to_json) })
        end

        check id: "post-version-select-all-checkbox"
        click_link "subnav-undo-selected"

        assert_notice "1/2 changes undone. Error: <b>Access denied</b>"
        assert_equal("bkub tagme", @post.reload.tag_string)
      end

      should "show the validation errors when undoing a version would make the post invalid" do
        as(@user) { @post.update!(source: "https://example.com") }
        @post.versions.third.tap { |third| third.source = "https://example.com/#{"x" * 1200}" }.save!(validate: false)
        visit post_versions_path(search: { post_id: @post.id })

        find("tr[data-id='#{@post.versions.last.id}'] .post-version-select-checkbox").check
        click_link "subnav-undo-selected"

        assert_notice "0/1 changes undone. Error: Source is too long (maximum is 1200 characters)"
        assert_equal("https://example.com", @post.reload.source)
      end

      should "show an error when undoing a version fails without an error message" do
        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/undo.json", ->(route, _request) { route.fulfill(status: 500, contentType: "application/json", body: { success: false, message: "" }.to_json) })
        end

        check id: "post-version-select-all-checkbox"
        click_link "subnav-undo-selected"

        assert_notice "0/2 changes undone. Error: Couldn't undo the next change."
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
