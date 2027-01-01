require "test_helper"

class NavbarComponentTest < ViewComponent::TestCase
  context "The NavbarComponent" do
    should "render the main navigation" do
      render_inline(NavbarComponent.new(current_user: User.anonymous))

      assert_css("header#top")
      assert_css("nav#nav")
      assert_text("Posts")
    end

    should "render moderator alerts for pending reports and unread dmails" do
      moderator = create(:moderator_user, unread_dmail_count: 2)
      create(:moderation_report, status: :pending)

      render_inline(NavbarComponent.new(current_user: moderator))

      assert_css("#nav")
      assert_css("#main-menu a", text: "My Account (2)")
      assert_css("#nav-reports .badge-blue", text: "1")
    end

    should "render pending DMCA requests for superadmins" do
      create(:dmca_request)
      render_inline(NavbarComponent.new(current_user: create(:superadmin_user)))

      assert_css("#nav-dmca .badge-blue", text: "1")
    end

    should "not link to comments or the forum when they're disabled" do
      Danbooru.config.stubs(:comments_enabled?).returns(false)
      Danbooru.config.stubs(:forum_enabled?).returns(false)
      render_inline(NavbarComponent.new(current_user: User.anonymous))

      assert_css("#nav-posts")
      assert_no_css("#nav-comments")
      assert_no_css("#nav-forum")
    end

    should "only link to comments when the setting is true, even if it's a string" do
      Danbooru.config.stubs(:comments_enabled?).returns("true")
      render_inline(NavbarComponent.new(current_user: User.anonymous))
      assert_css("#nav-comments")

      Danbooru.config.stubs(:comments_enabled?).returns("false")
      render_inline(NavbarComponent.new(current_user: User.anonymous))
      assert_css("#nav-posts")
      assert_no_css("#nav-comments")
    end

    should "highlight the forum link for Gold users with unread topics" do
      user = create(:gold_user, last_forum_read_at: 1.day.ago)
      topic = as(create(:user)) { create(:forum_topic) }

      render_inline(NavbarComponent.new(current_user: user))
      assert_css("#nav-forum.forum-updated")

      topic.update_columns(updated_at: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
      render_inline(NavbarComponent.new(current_user: user))
      assert_css("#nav-forum")
      assert_no_css("#nav-forum.forum-updated")
    end

    should "render the Halloween logo on Halloween" do
      Danbooru.config.stubs(:enable_easter_eggs?).returns(true)

      travel_to(Time.zone.local(2026, 10, 31)) do
        render_inline(NavbarComponent.new(current_user: User.anonymous))
      end

      assert_css("#app-logo img[src*='halloween-logo-128x128']")
    end

    should "render the Christmas logo, name, and snow on Christmas" do
      Danbooru.config.stubs(:enable_easter_eggs?).returns(true)
      Danbooru.config.stubs(:app_name).returns("Danbooru")

      travel_to(Time.zone.local(2026, 12, 25)) do
        render_inline(NavbarComponent.new(current_user: User.anonymous))
      end

      assert_css("#app-logo img[src*='christmas-logo-128x128']")
      assert_css("#app-name", text: "Danb-HOHOHO-ru")
      assert_css("header#top.christmas")
    end
  end
end
