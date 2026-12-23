require "application_system_test_case"

class ModqueueSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "The modqueue" do
    setup do
      @approver = create(:approver_user)
      @posts = create_list(:post, 2, is_pending: true)
      fast_signin @approver
      visit modqueue_index_path
    end

    should "approve and reject posts with the approval buttons" do
      within("#post_#{@posts.first.id}") { click_link "Approve" }

      assert_notice(/##{@posts.first.id} was approved/)
      assert_no_selector "#post_#{@posts.first.id}"

      within("#post_#{@posts.second.id}") do
        find(".popup-menu-button").click
        click_link "Poor quality"
      end

      assert_notice(/##{@posts.second.id} was rejected/)
      assert_no_selector "#post_#{@posts.second.id}"

      assert_equal(@approver, @posts.first.reload.approver)
      assert_equal(["poor_quality"], @posts.second.disapprovals.map(&:reason))
    end

    should "reject posts one after another with the detailed rejection dialog" do
      @posts.each do |post|
        within("#post_#{post.id}") do
          find(".popup-menu-button").click
          click_link "Detailed Rejection"
        end

        within("dialog") do
          assert_selector ".dialog-title", text: "Rejection for post ##{post.id}"
          fill_in "post_disapproval_message", with: "bad tags on #{post.id}"
          click_button "Reject"
        end

        assert_notice(/##{post.id} was skipped/)
        assert_no_selector "dialog"
      end

      assert_equal(@posts.map { "bad tags on #{it.id}" }, @posts.map { it.disapprovals.last&.message })
    end

    should "edit an existing rejection from the post page" do
      post = @posts.first
      disapproval = create(:post_disapproval, post: post, user: @approver, reason: "poor_quality", message: "old reason")
      visit post_path(post)

      find(".popup-menu-button").click
      click_link "Detailed Rejection"

      within("dialog") do
        assert_selector ".dialog-title", text: "Edit rejection for post ##{post.id}"
        assert_field "post_disapproval_message", with: "old reason"
        fill_in "post_disapproval_message", with: "new reason"
        click_button "Update"
      end

      assert_no_selector "dialog"
      assert_text "new reason"
      assert_equal "new reason", disapproval.reload.message
    end
  end
end
