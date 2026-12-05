require "application_system_test_case"

class ModqueueSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

  context "The modqueue" do
    setup do
      @posts = create_list(:post, 2, is_pending: true)
      fast_signin create(:approver_user)
      visit modqueue_index_path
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
  end
end
