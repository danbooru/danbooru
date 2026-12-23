require "test_helper"

class UserEventDescriptionComponentTest < ViewComponent::TestCase
  context "The UserEventDescriptionComponent" do
    setup do
      @user = create(:user, name: "bkub")
    end

    should "have a message for every category" do
      assert_equal([], UserEvent.categories.keys - UserEventDescriptionComponent::MESSAGES.keys)
    end

    should "link to the user" do
      render_inline(UserEventDescriptionComponent.new(user_event: create(:user_event, user: @user, category: :password_change)))
      assert_text("bkub changed their password.", normalize_ws: true)
      assert_css("a", text: "bkub")

      render_inline(UserEventDescriptionComponent.new(user_event: create(:user_event, user: @user, category: :password_reset_request)))
      assert_text("Someone requested a password reset for bkub.", normalize_ws: true)
    end

    should "leave out the user" do
      render_inline(UserEventDescriptionComponent.new(user_event: create(:user_event, user: @user, category: :password_reset_request), show_user: false))
      assert_text("Had a password reset requested.")
      assert_no_css("a")
    end
  end
end
