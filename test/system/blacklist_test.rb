require "application_system_test_case"

class BlacklistSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  # Click the "..." button on the blacklist box, then click one of the options in the popup menu
  # (e.g. "Autoclose", "Show all", "Blur images").
  def toggle_blacklist_option(label)
    find("#blacklist-box .popup-menu-button").click
    find("#blacklist-box label", text: label).click
  end

  # Click the "Blacklisted" checkbox that enables or disables the entire blacklist.
  def toggle_blacklist_enabled
    find("#blacklist-box label", text: "Blacklisted").click
  end

  def assert_post_hidden(post)
    selector = post_selector(post)
    assert_hidden "#{selector}.blacklisted-hidden"
  end

  def assert_post_blurred(post)
    selector = post_selector(post)
    assert_visible "#{selector}.blacklisted-blurred"
    assert_no_selector "#{selector}.blacklisted-hidden"
  end

  def assert_post_not_blacklisted(post)
    selector = post_selector(post)
    assert_visible selector
    assert_no_selector "#{selector}.blacklisted-active"
  end

  context "Blacklists:" do
    setup do
      # Stub the blacklist everyone (including anonymous users) starts out with, so tests don't need to create
      # and sign in as a user just to control what's blacklisted.
      User.any_instance.stubs(:blacklisted_tags).returns("1girl\n2girls")

      @user = create(:user)
      @blacklisted_post = create(:post, tag_string: "1girl")
      @safe_post = create(:post, tag_string: "safe")
    end

    context "on the /posts page" do
      setup do
        visit posts_path
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end

      context "blacklist.blurimages" do
        should "blur blacklisted posts instead of hiding them when enabled" do
          toggle_blacklist_option("Blur images")

          assert_post_blurred @blacklisted_post
        end

        should "blur posts for newly added rules" do
          toggle_blacklist_option("Blur images")
          assert_post_blurred @blacklisted_post

          User.any_instance.stubs(:blacklisted_tags).returns("1girl\n2girls\nsafe")
          visit posts_path

          assert_post_blurred @blacklisted_post
          assert_post_blurred @safe_post
        end

        should "remove the blur setting of rules removed from the blacklist" do
          toggle_blacklist_option("Blur images")
          assert_post_blurred @blacklisted_post
          assert_not_nil page.evaluate_script(%{localStorage.getItem("blacklist.hideMethod:2girls")})

          User.any_instance.stubs(:blacklisted_tags).returns("1girl")
          visit posts_path

          assert_post_blurred @blacklisted_post
          assert_nil page.evaluate_script(%{localStorage.getItem("blacklist.hideMethod:2girls")})
        end
      end

      context "the blacklist box" do
        should "show the number of posts matching each rule" do
          create(:post, tag_string: "1girl")
          visit posts_path
          toggle_blacklist_enabled

          assert_selector "#blacklist-box a", text: "1girl"
          assert_equal "2", find("#blacklist-box a", text: "1girl").sibling(".post-count").text
        end

        should "open the rule's posts in a new tab without toggling the rule when it's ctrl+clicked" do
          toggle_blacklist_enabled
          assert_post_not_blacklisted @blacklisted_post

          window = window_opened_by { find("#blacklist-box a", text: "1girl").click(:control) }
          within_window(window) { assert_current_path posts_path(tags: "1girl") }
          assert_post_not_blacklisted @blacklisted_post
        end

        should "show the Blacklisted toggle as partially checked when some rules are disabled" do
          create(:post, tag_string: "2girls")
          visit posts_path
          toggle_blacklist_enabled
          assert_post_not_blacklisted @blacklisted_post

          toggle = find("#blacklist-box input[data-shortcut='b']", visible: :all)
          assert_equal false, toggle.evaluate_script("this.indeterminate")

          find("#blacklist-box a", text: "1girl").click
          assert_post_hidden @blacklisted_post
          assert_equal true, toggle.evaluate_script("this.indeterminate")
        end

        should "hide rules for posts that were removed from the page when the blacklist is reapplied" do
          toggle_blacklist_enabled
          assert_selector "#blacklist-box a", text: "1girl"

          page.execute_script(%{$("#{post_selector(@blacklisted_post)}").remove(); $("#blacklist-box").get(0).blacklist.apply();})

          assert_no_selector "#blacklist-box a", text: "1girl"
        end
      end

      context "blacklist.showall" do
        should "only show rules matching posts by default, and all rules when enabled" do
          toggle_blacklist_enabled

          assert_visible "#blacklist-box a", text: "1girl"
          assert_no_selector "#blacklist-box a", text: "2girls"

          toggle_blacklist_option("Show all")

          assert_visible "#blacklist-box a", text: "1girl"
          assert_visible "#blacklist-box a", text: "2girls"
        end
      end

      context "blacklist.autocollapse" do
        should "automatically collapse the blacklist box when toggling the blacklist, by default" do
          assert_hidden "#blacklist-box a", text: "1girl"

          toggle_blacklist_enabled
          assert_visible "#blacklist-box a", text: "1girl"

          toggle_blacklist_enabled
          assert_hidden "#blacklist-box a", text: "1girl"
        end

        should "not collapse the blacklist box when toggling the blacklist, when disabled" do
          toggle_blacklist_option("Autoclose")
          assert_hidden "#blacklist-box a", text: "1girl"

          toggle_blacklist_enabled
          assert_hidden "#blacklist-box a", text: "1girl"

          toggle_blacklist_enabled
          assert_hidden "#blacklist-box a", text: "1girl"
        end
      end

      context "toggling the blacklist" do
        should "toggle all rules, including rules not matching any posts on the current page" do
          @other_post = create(:post, tag_string: "2girls")

          visit posts_path(tags: "1girl")
          toggle_blacklist_enabled
          assert_post_not_blacklisted @blacklisted_post

          visit posts_path(tags: "2girls")
          assert_post_not_blacklisted @other_post
          toggle_blacklist_enabled
          assert_post_hidden @other_post

          visit posts_path(tags: "1girl")
          assert_post_hidden @blacklisted_post
        end

        should "toggle all rules when b is pressed" do
          assert_post_hidden @blacklisted_post

          send_global_key("b")
          assert_post_not_blacklisted @blacklisted_post

          send_global_key("b")
          assert_post_hidden @blacklisted_post
        end
      end
    end

    context "a rule with multiple ratings" do
      setup do
        @questionable_post = create(:post, tag_string: "1girl", rating: "q")
        @explicit_post = create(:post, tag_string: "1girl", rating: "e")
        @sensitive_post = create(:post, tag_string: "1girl", rating: "s")
      end

      should "hide posts with any of the listed ratings" do
        User.any_instance.stubs(:blacklisted_tags).returns("rating:q,e")
        visit posts_path

        assert_post_hidden @questionable_post
        assert_post_hidden @explicit_post
        assert_post_not_blacklisted @sensitive_post
      end

      should "not hide posts with any of the excluded ratings" do
        User.any_instance.stubs(:blacklisted_tags).returns("1girl -rating:g,s")
        visit posts_path

        assert_post_hidden @questionable_post
        assert_post_hidden @explicit_post
        assert_post_not_blacklisted @sensitive_post
      end
    end

    context "a rule with a score" do
      setup do
        @low_post = create(:post, tag_string: "1girl", score: -5)
        @middle_post = create(:post, tag_string: "1girl", score: 5)
        @high_post = create(:post, tag_string: "1girl", score: 10)
      end

      should "hide posts with a score below the given score" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:<5")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_not_blacklisted @high_post
      end

      should "support the other comparison operators" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:<=-5\nscore:>=10")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_hidden @high_post
      end

      should "support exact scores and lists of scores" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:-5,>+5")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_hidden @high_post
      end

      should "support ranges of scores" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:..-5\nscore:6..10")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_hidden @high_post
      end

      should "support ranges of scores with the larger score first" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:10..5")
        visit posts_path

        assert_post_not_blacklisted @low_post
        assert_post_hidden @middle_post
        assert_post_hidden @high_post
      end

      should "not include the larger score in ranges with three dots" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:-5...5\nscore:10...6")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_not_blacklisted @high_post
      end

      should "not hide posts with a score in an excluded range" do
        User.any_instance.stubs(:blacklisted_tags).returns("1girl -score:5..")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_not_blacklisted @high_post
      end

      should "not hide posts with an excluded score" do
        User.any_instance.stubs(:blacklisted_tags).returns("1girl -score:<5")
        visit posts_path

        assert_post_not_blacklisted @low_post
        assert_post_hidden @middle_post
        assert_post_hidden @high_post
      end

      should "hide posts with an optional score" do
        User.any_instance.stubs(:blacklisted_tags).returns("~score:<5 ~score:10")
        visit posts_path

        assert_post_hidden @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_hidden @high_post
      end

      should "not hide anything when the score isn't a number" do
        User.any_instance.stubs(:blacklisted_tags).returns("score:abc\nscore:<\nscore:..\nscore:")
        visit posts_path

        assert_post_not_blacklisted @low_post
        assert_post_not_blacklisted @middle_post
        assert_post_not_blacklisted @high_post
      end
    end

    context "a rule with a tag count" do
      setup do
        @few_tags_post = create(:post, tag_string: "1girl solo")
        @many_tags_post = create(:post, tag_string: "1girl solo smile hat")
      end

      should "hide posts with a matching number of tags" do
        User.any_instance.stubs(:blacklisted_tags).returns("1girl tagcount:<4")
        visit posts_path

        assert_post_hidden @few_tags_post
        assert_post_not_blacklisted @many_tags_post
      end

      should "not hide posts with an excluded number of tags" do
        User.any_instance.stubs(:blacklisted_tags).returns("1girl -tagcount:1,2")
        visit posts_path

        assert_post_not_blacklisted @few_tags_post
        assert_post_hidden @many_tags_post
      end
    end

    context "a rule with an is: metatag" do
      setup do
        @general_post = create(:post, tag_string: "1girl", rating: "g")
        @sensitive_post = create(:post, tag_string: "1girl", rating: "s")
        @questionable_post = create(:post, tag_string: "1girl", rating: "q")
        @explicit_post = create(:post, tag_string: "1girl", rating: "e")
      end

      should "hide NSFW posts for is:nsfw" do
        User.any_instance.stubs(:blacklisted_tags).returns("is:nsfw")
        visit posts_path

        assert_post_not_blacklisted @general_post
        assert_post_not_blacklisted @sensitive_post
        assert_post_hidden @questionable_post
        assert_post_hidden @explicit_post
      end

      should "not hide SFW posts for -is:sfw" do
        User.any_instance.stubs(:blacklisted_tags).returns("1girl -is:sfw")
        visit posts_path

        assert_post_not_blacklisted @general_post
        assert_post_not_blacklisted @sensitive_post
        assert_post_hidden @questionable_post
        assert_post_hidden @explicit_post
      end

      should "hide posts with the given rating" do
        User.any_instance.stubs(:blacklisted_tags).returns("is:safe\nis:explicit")
        visit posts_path

        assert_post_not_blacklisted @general_post
        assert_post_hidden @sensitive_post
        assert_post_not_blacklisted @questionable_post
        assert_post_hidden @explicit_post
      end

      should "hide posts with the given status" do
        pending_post = create(:post, tag_string: "1girl", is_pending: true)
        User.any_instance.stubs(:blacklisted_tags).returns("is:pending")
        visit posts_path

        assert_post_hidden pending_post
        assert_post_not_blacklisted @general_post
      end
    end

    context "a rule with special characters" do
      should "hide posts with the tag" do
        User.any_instance.stubs(:blacklisted_tags).returns("panty_&_stocking_with_garterbelt\n\\m/\n'<o>'")
        post1 = create(:post, tag_string: "panty_&_stocking_with_garterbelt")
        post2 = create(:post, tag_string: "\\m/")
        post3 = create(:post, tag_string: "'<o>'")
        visit posts_path

        assert_post_hidden post1
        assert_post_hidden post2
        assert_post_hidden post3
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /comments page" do
      setup do
        as(@user) { create(:comment, post: @blacklisted_post) }
        as(@user) { create(:comment, post: @safe_post) }

        visit comments_path
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /comments page, grouped by comment" do
      setup do
        as(@user) { create(:comment, post: @blacklisted_post) }
        as(@user) { create(:comment, post: @safe_post) }

        visit comments_path(group_by: "comment")
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /favorites page" do
      setup do
        create(:favorite, user: @user, post: @blacklisted_post)
        create(:favorite, user: @user, post: @safe_post)

        visit favorites_path
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /post_votes page" do
      setup do
        create(:post_vote, user: @user, post: @blacklisted_post)
        create(:post_vote, user: @user, post: @safe_post)

        fast_signin @user
        visit post_votes_path
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /comment_votes page" do
      setup do
        blacklisted_comment = as(@user) { create(:comment, post: @blacklisted_post) }
        safe_comment = as(@user) { create(:comment, post: @safe_post) }

        create(:comment_vote, user: @user, comment: blacklisted_comment)
        create(:comment_vote, user: @user, comment: safe_comment)

        fast_signin @user
        visit comment_votes_path
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /artist_commentaries page" do
      setup do
        create(:artist_commentary, post: @blacklisted_post)
        create(:artist_commentary, post: @safe_post)

        visit artist_commentaries_path
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        assert_post_hidden @blacklisted_post
        assert_post_not_blacklisted @safe_post
      end
    end

    context "on the /post/ID page" do
      should "hide blacklisted posts and show non-blacklisted posts" do
        visit post_path(@blacklisted_post)
        assert_hidden ".image-container.blacklisted-hidden"

        visit post_path(@safe_post)
        assert_visible ".image-container"
        assert_no_selector ".image-container.blacklisted-active"
      end

      should "blur videos and Flash files when blurring is enabled" do
        video = create(:post_with_file, filename: "webm/test-512x512.webm", tag_string: "1girl")
        flash = create(:post_with_file, filename: "swf/compressed.swf", tag_string: "1girl")

        visit post_path(video)
        toggle_blacklist_option("Blur images")
        assert_visible ".image-container.blacklisted-blurred .video-component"
        assert_match(/blur/, page.evaluate_script(%{getComputedStyle(document.querySelector(".image-container .video-component")).filter}))

        visit post_path(flash)
        assert_visible ".image-container.blacklisted-blurred .flash-player"
        assert_match(/blur/, page.evaluate_script(%{getComputedStyle(document.querySelector(".image-container .flash-player")).filter}))
      end
    end

    context "on the edit note page" do
      setup do
        @blacklisted_note = as(@user) { create(:note, post: @blacklisted_post) }
        @safe_note = as(@user) { create(:note, post: @safe_post) }
        fast_signin @user
      end

      should "hide blacklisted posts and show non-blacklisted posts" do
        visit edit_note_path(@blacklisted_note)
        assert_hidden ".image-container.blacklisted-hidden"

        visit edit_note_path(@safe_note)
        assert_visible ".image-container"
        assert_no_selector ".image-container.blacklisted-active"
      end

      should "blur blacklisted posts when blurring is enabled" do
        visit edit_note_path(@blacklisted_note)
        toggle_blacklist_option("Blur images")

        assert_visible ".image-container.blacklisted-blurred"
        assert_match(/blur/, page.evaluate_script(%{getComputedStyle(document.querySelector(".image-container img")).filter}))
      end
    end
  end
end
