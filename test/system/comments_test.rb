require "application_system_test_case"

class CommentsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Comments:" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @post = create(:post)
    end

    context "a comment below the score threshold" do
      setup do
        @comment = as(@user) { create(:comment, post: @post, score: -10) }
        visit post_path(@post)
      end

      should "be hidden, and become visible when clicked" do
        assert_hidden "#comment_#{@comment.id} .body"

        assert_no_navigation { find("#comment_#{@comment.id} .unhide-comment-link").click }

        assert_visible "#comment_#{@comment.id} .body", text: @comment.body
      end

      should "hide the vote buttons until the comment is unhidden" do
        assert_hidden "#comment_#{@comment.id} .comment-votes"

        assert_no_navigation { find("#comment_#{@comment.id} .unhide-comment-link").click }

        assert_visible "#comment_#{@comment.id} .comment-votes"
      end
    end

    context "the comment's Report button" do
      should "show an error if the report can't be submitted" do
        comment = as(@user) { create(:comment, post: @post) }
        fast_signin create(:user)
        visit post_path(@post)

        find("#comment_#{comment.id} .popup-menu-button").click
        click_link "Report"
        within("dialog") do
          fill_in "Reason", with: "x" * 141
          click_button "Report"
        end

        assert_notice "Reason is too long (maximum is 140 characters)"
        assert_selector "#notice.notice-error"
      end
    end

    context "the comment's Edit button" do
      setup do
        @comment = as(@user) { create(:comment, creator: @user, post: @post, body: "the original comment") }

        fast_signin @user
        visit post_path(@post)
      end

      should "reveal the comment's edit form" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          click_link "Edit"
        end

        assert_visible "#comment_#{@comment.id} .edit_comment"
        assert_equal @comment.body, find("#comment_#{@comment.id} .edit_comment textarea.dtext").value
        assert_no_selector ".popup-menu-content"
      end

      should "update the comment without navigating to a separate page" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          click_link "Edit"

          find(".edit_comment textarea.dtext").set("the edited comment")
          click_button "Update"
        end

        assert_current_path post_path(@post)
        assert_text "the edited comment"
      end

      should "keep an unsaved edit when the edit form is reopened" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          click_link "Edit"
          find(".edit_comment textarea.dtext").set("an unsaved edit")
          click_button "Cancel"

          find(".popup-menu-button").click
          click_link "Edit"
        end

        assert_selector "#comment_#{@comment.id} .edit_comment", count: 1
        assert_equal "an unsaved edit", find("#comment_#{@comment.id} .edit_comment textarea.dtext").value
      end

      should "open the edit page in a new tab when Edit is ctrl+clicked" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          new_window = window_opened_by { find_link("Edit").click(:control) }
          within_window(new_window) { assert_current_path edit_comment_path(@comment.id) }
        end

        assert_no_selector "#comment_#{@comment.id} .edit_comment"
      end

      should "show an error if the comment can't be edited anymore" do
        @comment.update!(is_deleted: true)

        assert_no_navigation do
          within "#comment_#{@comment.id}" do
            find(".popup-menu-button").click
            click_link "Edit"
          end
        end

        assert_notice "Access denied"
        assert_no_selector "#comment_#{@comment.id} .edit_comment"
      end
    end

    context "the comment's dropdown menu" do
      setup do
        @comment = as(@user) { create(:comment, post: @post) }
        visit post_path(@post)
      end

      should "copy the comment's id when clicking Copy ID" do
        skip_without_clipboard

        assert_no_navigation do
          within "#comment_#{@comment.id}" do
            find(".popup-menu-button").click
            click_link "Copy ID"
          end
        end

        assert_notice "Copied!"

        assert_clipboard "comment ##{@comment.id}"

        assert_no_navigation { find("#close-notice-link").click }
        assert_hidden "#notice"
      end

      should "copy the comment's link when clicking Copy Link" do
        skip_without_clipboard

        assert_no_navigation do
          within "#comment_#{@comment.id}" do
            find(".popup-menu-button").click
            click_link "Copy Link"
          end
        end

        assert_notice "Copied!"
        assert_clipboard(/#{Regexp.escape(comment_path(@comment))}\z/)
      end

      should "open the comment in a new tab without copying the link when Copy Link is ctrl+clicked" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          new_window = window_opened_by { find_link("Copy Link").click(:control) }
          within_window(new_window) { assert_selector "#comment_#{@comment.id}:target" }
        end

        assert_no_text "Copied!"
      end
    end

    context "the comment's dropdown menu, as a moderator" do
      setup do
        @moderator = create(:moderator_user, created_at: 1.month.ago)
        @comment = as(@moderator) { create(:comment, post: @post) }

        fast_signin @moderator
        visit post_path(@post)
      end

      should "ask for confirmation before deleting the comment" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          click_and_accept_confirm(find_link("Delete"), "Are you sure you want to delete this comment?")
        end

        assert_selector "#comment_#{@comment.id}[data-is-deleted='true']"
      end

      should "not jump to the comment when deleting it is cancelled" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          dismiss_confirm { click_link "Delete" }
        end

        assert_no_selector "#comment_#{@comment.id}:target"
        assert_selector "#comment_#{@comment.id}[data-is-deleted='false']"
      end

      should "ask for confirmation before stickying the comment" do
        within "#comment_#{@comment.id}" do
          find(".popup-menu-button").click
          click_and_accept_confirm(find_link("Sticky"), "Are you sure you want to sticky this comment?")
        end

        assert_selector "#comment_#{@comment.id}[data-is-sticky='true']"
      end
    end

    context "clicking Reply on a comment" do
      setup do
        @comment = as(@user) { create(:comment, creator: @user, post: @post, body: "the original comment") }

        fast_signin @user
        visit post_path(@post)
      end

      should "open the comment form pre-filled with a quote of the comment" do
        within "#comment_#{@comment.id}" do
          click_link "Reply"
        end

        editor_value = find(".new-comment textarea.dtext", visible: :visible).value
        assert_includes editor_value, "#{@user.name} said in comment ##{@comment.id}:"
        assert_includes editor_value, @comment.body
      end
    end

    should "open the new comment page in a new tab when Leave a comment is ctrl+clicked" do
      fast_signin @user
      visit post_path(@post)

      window = window_opened_by { find(".new-comment .expand-comment-response").click(:control) }
      within_window(window) { assert_current_path new_comment_path(comment: { post_id: @post.id }) }

      assert_visible ".new-comment .expand-comment-response"
      assert_hidden ".new-comment form"
    end

    context "clicking a quoted comment" do
      setup do
        @quoted_comment = as(@user) { create(:comment, post: @post, body: "the original comment") }
        @reply_comment = as(@user) { create(:comment, post: @post, body: @quoted_comment.quoted_response) }

        visit post_path(@post)
      end

      should "select the quoted comment without reloading the page" do
        within "#comment_#{@reply_comment.id}" do
          find(".dtext-comment-id-link").click
        end

        assert_equal "comment_#{@quoted_comment.id}", page.evaluate_script("document.querySelector(':target')?.id")
        assert page.current_url.end_with?("#comment_#{@quoted_comment.id}")
      end

      should "open the quoted comment in a new tab when it's ctrl+clicked" do
        window = window_opened_by { find("#comment_#{@reply_comment.id} .dtext-comment-id-link").click(:control) }

        within_window(window) { assert_selector "#comment_#{@quoted_comment.id}:target" }
        assert_no_selector ":target"
      end
    end
  end
end

class CommentsMobileSystemTest < ApplicationSystemTestCase
  run_in :mobile_chromium

  context "Comments on a touchscreen:" do
    context "a link inside a spoiler" do
      should "not be opened by the tap that reveals the spoiler, only by the next one" do
        comment = as(create(:user)) { create(:comment, post: create(:post), body: "It's [spoiler][[touhou]][/spoiler]") }
        visit post_path(comment.post)
        spoiler = find("#comment_#{comment.id} .spoiler")

        assert_no_navigation do
          spoiler.with_playwright_element_handle(&:tap_point)
          assert_link "touhou"
          sleep 0.5
        end

        spoiler.with_playwright_element_handle(&:tap_point)
        assert_current_path wiki_page_path("touhou")
      end
    end
  end
end
