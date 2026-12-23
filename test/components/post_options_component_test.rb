require "test_helper"

class PostOptionsComponentTest < ViewComponent::TestCase
  include Rails.application.routes.url_helpers

  def render_options(post, current_user: User.anonymous)
    as(current_user) do
      render_inline(PostOptionsComponent.new(post: Post.find(post.id), current_user: current_user))
    end
  end

  def assert_options(*options)
    options.each { |option| assert_css("#post-option-#{option}", count: 1) }
  end

  def assert_no_options(*options)
    options.each { |option| assert_no_css("#post-option-#{option}") }
  end

  context "The PostOptionsComponent" do
    setup do
      @user = create(:user)
      @approver = create(:approver)
      @mod = create(:moderator_user)
      @admin = create(:admin_user)
    end

    should "only show the viewing options to anonymous users" do
      render_options(create(:post))

      assert_equal(%w[resize-to-window view-large view-original find-similar download], page.all("li").map { |li| li[:id].delete_prefix("post-option-") })
    end

    should "tell crawlers not to follow the find similar link" do
      render_options(create(:post))

      assert_css("#post-option-find-similar a[rel~=nofollow]")
    end

    should "show the editing options to members" do
      post = create(:post)
      render_options(post, current_user: @user)

      assert_options("add-to-favorites", "remove-from-favorites", "edit", "add-to-pool", "add-note", "add-commentary", "add-fav-group", "flag")
      assert_css("#post-option-add-to-pool a[href='/pool_element/new?post_id=#{post.id}'][data-dialog='add to pool']")
      assert_css("#post-option-add-note a[href='#{new_note_path(note: { post_id: post.id })}']")
      assert_no_options("copy-notes", "approve", "delete", "ban", "expunge", "replace-image", "regenerate-preview")
    end

    should "not show the editing options to banned users" do
      render_options(create(:post), current_user: create(:banned_user))

      assert_options("find-similar", "download")
      assert_no_options("add-to-favorites", "edit", "add-to-pool", "add-fav-group", "flag")
    end

    should "not show links to the file or editing options on a post the user can't see" do
      render_options(create(:post, is_banned: true), current_user: @user)

      assert_options("find-similar")
      assert_no_options("resize-to-window", "view-large", "view-original", "download", "add-to-favorites", "edit", "flag")
    end

    should "not show the image size options on a post without a sample" do
      render_options(create(:post, image_width: 100, image_height: 100))

      assert_options("resize-to-window", "download")
      assert_no_options("view-large", "view-original")
    end

    should "not show the image size options on ugoiras" do
      render_options(create(:post, file_ext: "zip", media_asset: build(:media_asset, file_ext: "zip")))

      assert_options("resize-to-window", "download")
      assert_no_options("view-large", "view-original")
    end

    should "not show the add note option on videos" do
      render_options(create(:post, file_ext: "mp4", media_asset: build(:media_asset, file_ext: "mp4", duration: 1.0)), current_user: @user)

      assert_options("edit", "add-commentary")
      assert_no_options("add-note")
    end

    should "use untagged filenames if the user disabled tagged filenames" do
      post = create(:post, tag_string: create(:copyright_tag, name: "touhou").name)
      Danbooru.config.stubs(:media_asset_file_url).returns("/untagged.jpg")
      Danbooru.config.stubs(:media_asset_file_url).with(anything, post.seo_tags).returns("/tagged.jpg")

      render_options(post, current_user: @user)
      assert_css("#post-option-download a[href$='/tagged.jpg?download=1']")

      render_options(post, current_user: create(:user, disable_tagged_filenames: true))
      assert_css("#post-option-download a[href$='/untagged.jpg?download=1'][download='#{post.md5}.#{post.file_ext}']")
    end

    should "only show the favorite link that applies" do
      post = create(:post)
      render_options(post, current_user: @user)
      assert_no_css("#add-to-favorites[style]")
      assert_css("#remove-from-favorites[style='display: none;']", visible: :all)

      create(:favorite, post: post, user: @user)
      render_options(post, current_user: @user)
      assert_css("#add-to-favorites[style='display: none;']", visible: :all)
      assert_no_css("#remove-from-favorites[style]")
    end

    should "show the copy notes option on posts with notes" do
      render_options(create(:post, last_noted_at: Time.zone.now), current_user: @user)

      assert_options("copy-notes")
    end

    should "show the appeal option instead of the flag option on deleted posts" do
      render_options(create(:deleted_post), current_user: @user)

      assert_options("appeal")
      assert_no_options("flag")
    end

    should "not show the flag or appeal options on posts in the modqueue" do
      render_options(create(:pending_post), current_user: @user)
      assert_no_options("flag", "appeal")

      render_options(create(:post_flag).post, current_user: @user)
      assert_no_options("flag", "appeal")

      render_options(create(:post_appeal).post, current_user: @user)
      assert_no_options("flag", "appeal")
    end

    should "show the approval options to approvers" do
      render_options(create(:post), current_user: @approver)
      assert_options("delete", "ban")
      assert_no_options("approve", "undelete", "unban", "expunge", "replace-image", "regenerate-preview")

      render_options(create(:pending_post), current_user: @approver)
      assert_options("approve", "delete")
      assert_no_options("undelete")

      render_options(create(:deleted_post), current_user: @approver)
      assert_options("undelete")
      assert_no_options("approve", "delete")

      render_options(create(:post, is_banned: true), current_user: @approver)
      assert_options("unban")
      assert_no_options("ban")
    end

    should "not show the approval options to banned approvers" do
      approver = create(:banned_user, level: User::Levels::APPROVER)
      post = create(:deleted_post, parent: create(:post))
      create(:favorite, post: post)

      render_options(post, current_user: approver)
      assert_no_options("move-favorites", "undelete", "ban")

      render_options(create(:pending_post), current_user: approver)
      assert_no_options("approve", "delete", "ban")
    end

    should "link the approval options to the post they're for" do
      post = create(:pending_post)
      render_options(post, current_user: @approver)
      assert_css("#post-option-approve a[data-method=post][href='#{post_approvals_path(post_id: post.id)}']", text: "Approve")
      assert_css("#post-option-delete a[data-method=delete][href='#{post_path(post)}']")
      assert_css("#post-option-ban a[data-method=post][href='#{ban_moderator_post_post_path(post)}']")

      post = create(:deleted_post, is_banned: true)
      render_options(post, current_user: @approver)
      assert_css("#post-option-undelete a[data-method=post][href='#{post_approvals_path(post_id: post.id)}']", text: "Undelete")
      assert_css("#post-option-unban a[data-method=post][href='#{unban_moderator_post_post_path(post)}']")
    end

    should "only let admins approve their own uploads" do
      render_options(create(:pending_post, uploader: @approver), current_user: @approver)
      assert_no_options("approve")

      render_options(create(:pending_post, uploader: @admin), current_user: @admin)
      assert_options("approve")

      render_options(create(:deleted_post, uploader: @admin), current_user: @admin)
      assert_options("undelete")
    end

    should "not show the approve or undelete options to anyone who already approved the post, except admins" do
      other_approver = create(:approver)
      post = create(:pending_post)
      create(:post_approval, post: post, user: @admin)
      post.reload.update!(is_flagged: true)
      create(:post_approval, post: post.reload, user: @approver)
      post.reload.update!(is_flagged: true)
      create(:post_approval, post: post.reload, user: other_approver)

      post.reload.update!(is_flagged: true)
      render_options(post, current_user: @approver)
      assert_no_options("approve")
      render_options(post, current_user: other_approver)
      assert_no_options("approve")
      render_options(post, current_user: @admin)
      assert_options("approve")

      post.reload.update!(is_flagged: false, is_deleted: true)
      render_options(post, current_user: @approver)
      assert_no_options("undelete")
      render_options(post, current_user: other_approver)
      assert_no_options("undelete")
      render_options(post, current_user: @admin)
      assert_options("undelete")
    end

    should "only show the move favorites option on deleted child posts with favorites" do
      render_options(create(:deleted_post, parent: create(:post)), current_user: @approver)
      assert_no_options("move-favorites")

      post = create(:post, parent: create(:post))
      create(:favorite, post: post)
      render_options(post, current_user: @approver)
      assert_no_options("move-favorites")

      post.update!(is_deleted: true)
      render_options(post, current_user: @approver)
      assert_css("#post-option-move-favorites a[href='/moderator/post/posts/#{post.id}/confirm_move_favorites']")

      render_options(post, current_user: @user)
      assert_no_options("move-favorites")
    end

    should "show the file options to moderators, but only show expunge to admins" do
      post = create(:post)

      render_options(post, current_user: @mod)
      assert_options("replace-image", "regenerate-preview")
      assert_no_options("expunge")

      render_options(post, current_user: @admin)
      assert_css("#post-option-expunge a[href='/moderator/post/posts/#{post.id}/expunge']")
    end
  end
end
