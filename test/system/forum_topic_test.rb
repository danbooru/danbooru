require "application_system_test_case"

class ForumTopicsSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  context "Forum topics:" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @topic = create(:forum_topic, creator: @user, original_post: build(:forum_post, creator: @user, body: "the original post"))
      @forum_post = create(:forum_post, topic: @topic, creator: @user, body: "the original comment")
    end

    context "the post's Edit button" do
      setup do
        fast_signin @user
        visit forum_topic_path(@topic)
      end

      should "reveal the post's edit form" do
        within "#forum_post_#{@forum_post.id}" do
          find(".popup-menu-button").click
          click_link "Edit"
        end

        assert_visible "#forum_post_#{@forum_post.id} .edit_forum_post"
        assert_equal @forum_post.body, find("#forum_post_#{@forum_post.id} .edit_forum_post textarea.dtext").value
      end
    end

    context "ctrl+clicking a link that shows a form" do
      setup do
        fast_signin @user
        visit forum_topic_path(@topic)
      end

      should "open the post's edit page in a new tab" do
        within "#forum_post_#{@forum_post.id}" do
          find(".popup-menu-button").click
          window = window_opened_by { find("a.edit_forum_post_link").click(:control) }
          within_window(window) { assert_current_path edit_forum_post_path(@forum_post) }
        end

        assert_hidden "#forum_post_#{@forum_post.id} .edit_forum_post"
      end

      should "open the topic's edit page in a new tab" do
        within "#forum_post_#{@topic.original_post.id}" do
          find(".popup-menu-button").click
          window = window_opened_by { find("a.edit_forum_topic_link").click(:control) }
          within_window(window) { assert_current_path edit_forum_topic_path(@topic) }
        end

        assert_hidden "#forum_post_#{@topic.original_post.id} .edit_forum_topic"
      end

      should "open the new reply page in a new tab" do
        window = window_opened_by { find("#new-response-link").click(:control) }
        within_window(window) { assert_current_path new_forum_post_path(topic_id: @topic.id) }

        assert_hidden "#topic-response"
      end
    end

    context "the post's dropdown menu" do
      setup do
        visit forum_topic_path(@topic)
      end

      should "copy the post's id when clicking Copy ID" do
        skip_without_clipboard

        assert_no_navigation do
          within "#forum_post_#{@forum_post.id}" do
            find(".popup-menu-button").click
            click_link "Copy ID"
          end
        end

        assert_notice "Copied!"
        assert_clipboard "forum ##{@forum_post.id}"
      end

      should "copy the post's link when clicking Copy Link" do
        skip_without_clipboard

        assert_no_navigation do
          within "#forum_post_#{@forum_post.id}" do
            find(".popup-menu-button").click
            click_link "Copy Link"
          end
        end

        assert_notice "Copied!"
        assert_clipboard(/#{Regexp.escape(forum_post_path(@forum_post))}\z/)
      end

      should "open the post in a new tab without copying the link when Copy Link is ctrl+clicked" do
        within "#forum_post_#{@forum_post.id}" do
          find(".popup-menu-button").click
          new_window = window_opened_by { find_link("Copy Link").click(:control) }
          within_window(new_window) { assert_selector "#forum_post_#{@forum_post.id}:target" }
        end

        assert_no_text "Copied!"
      end
    end

    context "clicking Reply on a post" do
      setup do
        fast_signin @user
        visit forum_topic_path(@topic)
      end

      should "open the topic's reply form pre-filled with a quote of the post" do
        within "#forum_post_#{@forum_post.id}" do
          click_link "Reply"
        end

        editor_value = find("#topic-response textarea.dtext", visible: :visible).value
        assert_includes editor_value, "#{@user.name} said in forum ##{@forum_post.id}:"
        assert_includes editor_value, @forum_post.body
      end

      should "add the quote of a second post after the first one" do
        reply = create(:forum_post, topic: @topic, creator: @user, body: "the second body")
        visit forum_topic_path(@topic)

        within("#forum_post_#{reply.id}") { click_link "Reply" }
        within("#topic-response") { assert_field type: "textarea", with: /the second body/ }

        within("#forum_post_#{@forum_post.id}") { click_link "Reply" }
        within("#topic-response") { assert_field type: "textarea", with: /the second body.*#{Regexp.escape(@forum_post.body)}/m }
      end
    end

    context "the vote buttons on a bulk update request's post" do
      setup do
        @bur = create(:bulk_update_request, user: @user)

        fast_signin @user
        visit forum_topic_path(@bur.forum_topic)
      end

      should "vote on the bur's post when clicked" do
        within "#forum-post-votes-for-#{@bur.forum_post.id}" do
          find("[title='Vote up']").click
        end

        assert_notice "Voted"
        assert_selector "#forum-post-votes-for-#{@bur.forum_post.id} .vote-score-up", text: @user.name
      end
    end

    context "the Mark all as read button" do
      setup do
        fast_signin @user
        visit forum_topics_path
      end

      should "ask for confirmation before marking all topics as read" do
        click_and_accept_confirm(find("#subnav-mark-all-as-read"), "Are you sure you want to mark all forum topics as read?")

        assert_notice "All topics marked as read"
      end
    end

    context "as a moderator" do
      setup do
        @moderator = create(:moderator_user, created_at: 1.month.ago)

        fast_signin @moderator
        visit forum_topic_path(@topic)
      end

      should "ask for confirmation before deleting the post" do
        within "#forum_post_#{@forum_post.id}" do
          find(".popup-menu-button").click
          click_and_accept_confirm(find_link("Delete"), "Are you sure you want to delete this forum post?")
        end

        assert_selector "#forum_post_#{@forum_post.id}[data-is-deleted='true']"
      end

      should "not jump to the post when deleting it is cancelled" do
        within "#forum_post_#{@forum_post.id}" do
          find(".popup-menu-button").click
          dismiss_confirm { click_link "Delete" }
        end

        assert_no_selector "#forum_post_#{@forum_post.id}:target"
        assert_selector "#forum_post_#{@forum_post.id}[data-is-deleted='false']"
      end

      should "ask for confirmation before locking the topic" do
        within "#forum_post_#{@topic.original_post.id}" do
          find(".popup-menu-button").click
          click_and_accept_confirm(find_link("Lock"), "Are you sure you want to lock this forum topic?")
        end

        assert_selector ".notice", text: "This topic has been locked."
      end

      should "ask for confirmation before stickying the topic" do
        within "#forum_post_#{@topic.original_post.id}" do
          find(".popup-menu-button").click
          click_and_accept_confirm(find_link("Sticky"), "Are you sure you want to sticky this forum topic?")
        end

        assert_selector "a", text: "Unsticky", visible: :all
      end

      should "ask for confirmation before deleting the topic" do
        within "#forum_post_#{@topic.original_post.id}" do
          find(".popup-menu-button").click
          click_and_accept_confirm(find_link("Delete"), "Are you sure you want to delete this forum topic?")
        end

        assert_selector "h1 .locked-topic", text: "(deleted)"
      end
    end
  end
end
