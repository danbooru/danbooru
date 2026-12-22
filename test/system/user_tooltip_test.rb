require "application_system_test_case"

class UserTooltipSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "User tooltips" do
    setup do
      @user = create(:user, name: "tooltipuser", created_at: 1.month.ago)
    end

    should "show the tooltip when hovering over a user link" do
      comment = as(@user) { create(:comment, creator: @user, body: "A comment.") }

      visit comment_path(comment)
      find(".comment a.user", text: "tooltipuser").hover
      assert_selector ".user-tooltip", text: "tooltipuser"
    end

    should "show the tooltip when hovering over a mention" do
      comment = as(@user) { create(:comment, creator: @user, body: "@tooltipuser") }

      visit comment_path(comment)
      find(".dtext-user-mention-link").hover
      assert_selector ".user-tooltip", text: "tooltipuser"
    end
  end
end
