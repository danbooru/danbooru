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
    end

    context "the Ignore link" do
      setup do
        fast_signin @user
        visit forum_topic_path(@topic)
      end

      should "ignore and unignore the topic without reloading the page" do
        page.execute_script("window.notReloaded = true")

        accept_confirm { click_link "Ignore" }
        assert_notice "Topic ignored"
        assert_link "Unignore"
        assert_no_link "Mark as unread"
        assert_equal "ignored", ForumTopicVisit.find_by!(user: @user, forum_topic: @topic).status

        click_link "Unignore"
        assert_notice "Topic unignored"
        assert_link "Ignore"
        assert_link "Mark as unread"
        assert_equal "normal", ForumTopicVisit.find_by!(user: @user, forum_topic: @topic).status
        assert_equal true, page.evaluate_script("window.notReloaded")
      end

      should "not show the notice again on the next page" do
        accept_confirm { click_link "Ignore" }
        assert_notice "Topic ignored"

        visit forum_topic_path(@topic)
        assert_link "Unignore"
        assert_no_selector "#notice", visible: :visible
      end

      should "not ignore the topic when the confirmation is cancelled" do
        dismiss_confirm { click_link "Ignore" }

        assert_link "Ignore"
        assert_equal false, ForumTopicVisit.exists?(user: @user, forum_topic: @topic, status: :ignored)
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

      should "show notices from Javascript after a notice from a Turbo Stream" do
        find("#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote up']").click
        assert_notice "Voted"

        page.execute_script("Danbooru.Notice.error('Something failed')")
        assert_notice "Something failed"
        assert_selector "#notice.notice-error"

        find("#close-notice-link").click
        assert_no_selector "#notice", visible: :visible
      end

      should "remove the vote when the user's vote is clicked" do
        create(:forum_post_vote, forum_post: @bur.forum_post, creator: @user, score: 1)
        visit forum_topic_path(@bur.forum_topic)

        find("#forum-post-votes-for-#{@bur.forum_post.id} .vote-score-up [title='Remove vote']").click

        assert_notice "Unvoted"
        assert_no_selector "#forum-post-votes-for-#{@bur.forum_post.id} .vote-score-up"
        assert_selector "#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote up']"
      end

      should "show the validation error when the user already voted" do
        create(:forum_post_vote, forum_post: @bur.forum_post, creator: @user, score: 1)
        find("#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote down']").click

        assert_notice "Your vote has already been taken"
        assert_selector "#notice.notice-error"
      end

      should "show an error when the server can't be reached" do
        stub_browser_request("**/forum_post_votes*", &:abort)
        find("#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote up']").click

        assert_notice "Request failed. Try again."
        assert_selector "#notice.notice-error"
        assert_selector "#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote up']"
      end

      should "show the error when voting fails" do
        @bur.forum_topic.update!(min_level: User::Levels::ADMIN)
        find("#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote up']").click

        assert_notice "Access denied"
        assert_selector "#forum-post-votes-for-#{@bur.forum_post.id} [title='Vote up']"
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
