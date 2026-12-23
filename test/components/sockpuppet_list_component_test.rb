require "test_helper"

class SockpuppetListComponentTest < ViewComponent::TestCase
  context "The SockpuppetListComponent" do
    setup do
      @mod = create(:moderator_user)
      @user = create(:user)
      @event = create(:user_event, user: @user, category: :login, ip_addr: "1.2.3.4")
      create(:ip_geolocation, ip_addr: "1.2.3.4", is_proxy: false)
    end

    should "show accounts that share a session or network with the user" do
      session_user = create(:user)
      ip_user = create(:banned_user)
      create(:user_event, user: session_user, category: :login, session_id: @event.session_id, ip_addr: "5.6.7.8")
      create(:user_event, user: ip_user, category: :login, ip_addr: "1.2.3.99")
      create(:ip_geolocation, ip_addr: "1.2.3.99", is_proxy: false, city: "Paris", country: "FR")

      render_inline(SockpuppetListComponent.new(user: @user, current_user: @mod))

      assert_link(session_user.pretty_name)
      assert_link(@event.session_id[0..6])
      assert_link(ip_user.pretty_name, class: "user-banned-color")
      assert_link("1.2.3.0/24")
      assert_link("Paris, FR")
      assert_text("Accounts with the same IP may not be the same user.")
    end

    should "not show anything if there aren't any other accounts" do
      render_inline(SockpuppetListComponent.new(user: @user, current_user: @mod))

      assert_no_text("Other Accounts")
    end

    should "not show anything to regular users" do
      create(:user_event, user: create(:user), category: :login, session_id: @event.session_id)

      render_inline(SockpuppetListComponent.new(user: @user, current_user: create(:user)))

      assert_no_text("Other Accounts")
    end

    should "not show other accounts of moderators" do
      other_mod = create(:moderator_user)
      event = create(:user_event, user: other_mod, category: :login)
      create(:user_event, user: create(:user), category: :login, session_id: event.session_id)

      render_inline(SockpuppetListComponent.new(user: other_mod, current_user: create(:admin_user)))

      assert_no_text("Other Accounts")
    end
  end
end
