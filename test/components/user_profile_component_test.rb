require "test_helper"

class UserProfileComponentTest < ViewComponent::TestCase
  def render_user(user, viewer: user)
    as(viewer) { render_inline(UserProfileComponent.new(user: user, current_user: viewer)) }
  end

  context "The UserProfileComponent" do
    setup do
      @user = create(:user, :with_email)
      @post = create(:post, uploader: @user, created_at: 10.days.ago)
      @points_to_max = UploadLimit.level_to_points(UploadLimit.points_to_level(UploadLimit::MAXIMUM_POINTS))
    end

    should "render" do
      render_user(@user)
      assert_text(@user.pretty_name)
    end

    should "link to edits by other users to the user's uploads" do
      render_user(@user)
      assert_link("view edits by others", href: Rails.application.routes.url_helpers.post_versions_path(search: { post: { uploader_name: @user.name }, updater_id_not: @user.id, is_new: false }))
    end

    should "show maximum slots reached" do
      @user.update!(upload_points: @points_to_max)
      render_user(@user)
      assert_selector("abbr[title='Maximum amount of upload slots reached.']", text: "40")
    end

    should "show points to next level" do
      @user.update!(upload_points: @points_to_max - 1)
      render_user(@user)
      assert_selector("abbr[title*='1 approved post needed for next level']", text: "39")
    end

    should "link the used upload slots to the posts using them" do
      post = create(:pending_post, uploader: @user)
      render_user(@user)
      link = page.find_link("1", href: /status%3Apending/)

      tags = Rack::Utils.parse_query(URI.parse(link[:href]).query)["tags"]
      assert_equal([post], Post.user_tag_match(tags, @user).to_a)
    end

    should "show the post limit of builders, but not contributors" do
      render_user(create(:builder_user))
      assert_css("tr", text: %r{Post Limit\s+0\s+/\s+\d+\s+\(help\)})

      render_user(create(:contributor_user))
      assert_css("tr", text: /Post Limit\s+none\s+\(help\)/)
    end

    should "show personal information when a user views their own profile" do
      render_user(@user, viewer: @user)

      assert_css("th", text: "Votes")
      assert_no_css(".user-email-address")
      assert_no_css("th", text: "Last Seen")
      assert_no_css("th", text: "Last IP")
    end

    should "show moderators that the email address is verified" do
      render_user(@user, viewer: create(:moderator_user))

      assert_css(".user-email-address .user-verified-email-icon")
      assert_no_css(".user-email-address .user-unverified-email-icon")
    end

    should "show moderators that the email address is unverified" do
      @user.email_address.update!(is_verified: false)
      render_user(@user, viewer: create(:moderator_user))

      assert_css(".user-email-address .user-unverified-email-icon")
      assert_no_css(".user-email-address .user-verified-email-icon")
    end

    should "only show saved searches to the user themselves" do
      create(:saved_search, user: @user, labels: ["alpha"], query: "blue_hair")

      render_user(@user)
      assert_css("th", text: "Saved Searches")
      assert_link("alpha")

      render_user(@user, viewer: create(:user))
      assert_no_css("th", text: "Saved Searches")
      assert_no_link("alpha")
    end

    should "not show personal information when a user views someone else's profile" do
      render_user(@user, viewer: create(:user))

      assert_no_css("th", text: "Votes")
      assert_no_css(".user-email-address")
      assert_no_css("th", text: "Last Seen")
      assert_no_css("th", text: "Last IP")
    end

    should "only link to the user's account activity for moderators" do
      render_user(@user, viewer: create(:moderator_user))
      assert_css("th", text: "User Activity")

      render_user(@user, viewer: create(:user))
      assert_no_css("th", text: "User Activity")
    end

    should "show everything when an admin views a user's profile" do
      admin = create(:admin_user)
      create(:favorite, user: @user, post: create(:post))
      create(:saved_search, user: @user, labels: ["alpha"], query: ["blue_hair"])
      create(:post, approver: @user)
      create(:post_flag, creator: @user, post: create(:post), reason: "bad")
      create(:moderation_report, creator: @user, model: create(:comment), reason: "submitted")
      create(:moderation_report, creator: create(:user), model: create(:comment, creator: @user), reason: "received")
      create(:user_name_change_request, user: @user, original_name: "old_name", desired_name: "new_name")

      render_user(@user, viewer: admin)

      assert_css("th", text: "Votes")
      assert_css(".user-email-address")
      assert_css("th", text: "Last Seen")
      assert_css("th", text: "Last IP")
      assert_css(".user-uploads .recent-posts-header", text: "Posts")
      assert_css(".user-favorites .recent-posts-header", text: "Favorites")
      assert_no_css("th", text: "Saved Searches")
      assert_css("th", text: "Approvals")
      assert_css("th", text: "Flags")
      assert_css("th", text: "Mod Reports")
      assert_css("th", text: "Previous Names")
      assert_text("old_name")
    end
  end
end
