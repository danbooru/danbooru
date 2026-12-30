require "test_helper"

class UpdateNoticeComponentTest < ViewComponent::TestCase
  context "The UpdateNoticeComponent" do
    setup do
      @user = create(:user)
      @mod = create(:moderator_user)
    end

    should "not show anything if the creator edited it soon after posting it" do
      comment = create(:comment, creator: @user, created_at: 1.hour.ago, updated_at: 56.minutes.ago)
      render_inline(UpdateNoticeComponent.new(record: comment, current_user: @user))

      assert_no_css(".edit-notice")
    end

    should "show the creator's name if they edited it later" do
      comment = create(:comment, creator: @user, created_at: 1.hour.ago, updated_at: 54.minutes.ago)
      render_inline(UpdateNoticeComponent.new(record: comment, current_user: @user))

      assert_css(".edit-notice", text: /Updated\s+by #{Regexp.escape(@user.pretty_name)}/)
    end

    should "only show the name of a moderator who edited it to other moderators" do
      comment = create(:comment, creator: @user, updater: @mod)

      render_inline(UpdateNoticeComponent.new(record: comment, current_user: @user))
      assert_css(".edit-notice", text: /Updated\s+by a moderator/)
      assert_no_text(@mod.pretty_name)

      render_inline(UpdateNoticeComponent.new(record: comment, current_user: create(:moderator_user)))
      assert_css(".edit-notice a", text: @mod.pretty_name)
    end

    should "show the name of a moderator who edited their own comment to everyone" do
      comment = create(:comment, creator: @mod, created_at: 1.hour.ago, updated_at: 30.minutes.ago)
      render_inline(UpdateNoticeComponent.new(record: comment, current_user: @user))

      assert_css(".edit-notice", text: /Updated\s+by #{Regexp.escape(@mod.pretty_name)}/)
    end

    should "not say who updated records that don't save it" do
      feedback = create(:user_feedback, created_at: 1.hour.ago, updated_at: 59.minutes.ago)
      render_inline(UpdateNoticeComponent.new(record: feedback, current_user: @user, interval: 0.minutes))

      assert_css(".edit-notice", text: "Updated")
      assert_no_css(".edit-notice a")
    end

    should "say who deleted a deleted record" do
      deleter = create(:user)
      comment = create(:comment, creator: @user, updater: deleter, is_deleted: true)
      render_inline(UpdateNoticeComponent.new(record: comment, current_user: @user))

      assert_css(".edit-notice", text: /Deleted\s+by #{Regexp.escape(deleter.pretty_name)}/)
    end

    should "not show anything if there is no record" do
      render_inline(UpdateNoticeComponent.new(record: nil, current_user: @user))

      assert_no_css(".edit-notice")
    end
  end
end
