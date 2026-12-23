require "application_system_test_case"

class MobileGesturesSystemTest < ApplicationSystemTestCase
  run_in :chromium, **MOBILE

  # Swipe across the screen with real touch events. `dx` < 0 swipes left, `dx` > 0 swipes right.
  #
  # The events are timestamped as if the swipe took exactly `duration` seconds, so a slow test machine doesn't make a
  # fast swipe look like a slow drag.
  #
  # @rbs from: Array[Integer] -- the [x, y] point where the swipe starts.
  # @rbs fingers: Integer -- how many fingers to swipe with. Extra fingers are placed 40px below the first one.
  # @rbs steps: Integer -- how many touch moves to send. Each one takes the browser about 30ms to process.
  # @rbs start_dy: Integer -- how far the finger first moves up or down before it starts moving sideways.
  def swipe(dx: 0, dy: 0, duration: 0.1, from: [200, 400], fingers: 1, steps: 5, start_dy: 0) # rubocop:disable Metrics/ParameterLists
    page.driver.with_playwright_page do |playwright_page|
      cdp = playwright_page.context.new_cdp_session(playwright_page)
      touch_points = lambda do |progress, y_offset = start_dy|
        (0...fingers).map do |finger|
          { id: finger, x: from[0] + (dx * progress), y: from[1] + (finger * 40) + (dy * progress) + y_offset }
        end
      end

      start_time = Time.now.to_f
      send_touch = lambda do |type, touch_points, progress|
        cdp.send_message("Input.dispatchTouchEvent", params: { type: type, touchPoints: touch_points, timestamp: start_time + (duration * progress) })
      end

      send_touch.call("touchStart", touch_points.call(0, 0), 0)
      send_touch.call("touchMove", touch_points.call(0), 0) if start_dy != 0
      (1..steps).each do |step|
        sleep duration / steps
        send_touch.call("touchMove", touch_points.call(step.to_f / steps), step.to_f / steps)
      end
      send_touch.call("touchEnd", [], 1)
    end
  end

  # @rbs return: Array[Integer] -- the [x, y] point in the middle of the element matching the CSS selector.
  def center_of(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const rect = document.querySelector(#{selector.to_json}).getBoundingClientRect();
        return [Math.round(rect.x + rect.width / 2), Math.round(rect.y + rect.height / 2)];
      })()
    JS
  end

  # Zoom the page in, as if the user pinch zoomed it.
  def pinch_zoom(scale)
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.context.new_cdp_session(playwright_page).send_message("Emulation.setPageScaleFactor", params: { pageScaleFactor: scale })
    end
  end

  def assert_not_navigated_after_swipe(**)
    assert_no_navigation do
      swipe(**)
      sleep 0.5
    end
  end

  # Scroll the page with a finger that starts on one of the video player's sliders.
  def scroll_from(selector)
    x, y = center_of(selector)
    assert page.evaluate_script("document.elementFromPoint(#{x}, #{y}).matches(#{selector.to_json})"), "#{selector} should be under the finger"

    page.execute_script("window.pointerEvents = []")
    swipe(dy: -200, from: [x, y], steps: 8)
    assert_equal ["pointercancel"], page.evaluate_script("window.pointerEvents"), "the browser should use the touch to scroll"
  end

  context "On the post index page" do
    setup do
      @posts = create_list(:post, 3)
      visit posts_path(page: 2, limit: 1)
    end

    should "go to the next page when swiping left" do
      swipe(dx: -200)
      assert_current_path(/page=3/)
    end

    should "go to the previous page when swiping right" do
      swipe(dx: 200)
      assert_current_path(/page=1/)
    end

    should "not navigate when scrolling vertically" do
      assert_not_navigated_after_swipe(dx: -80, dy: -300)
    end

    should "not navigate on a slow drag" do
      assert_not_navigated_after_swipe(dx: -100, duration: 1.0)
    end

    should "not navigate on a quick flick that's too short" do
      assert_not_navigated_after_swipe(dx: -55, duration: 0, steps: 1)
    end

    should "not navigate when swiping with two fingers" do
      assert_not_navigated_after_swipe(dx: -200, fingers: 2)
    end

    # A swipe that starts off slightly up or down makes the browser scroll the page. The browser doesn't count that as
    # the user interacting with the page, so if we navigated, the back button would skip this page afterwards.
    should "not navigate when the browser uses the touch to scroll" do
      assert_not_navigated_after_swipe(dx: -200, start_dy: -20)
    end

    should "not navigate when swiping right on the first page" do
      visit posts_path(page: 1, limit: 1)
      assert_not_navigated_after_swipe(dx: 200)
    end

    should "not navigate when the swipe starts in the search box" do
      assert_not_navigated_after_swipe(dx: -200, from: center_of("#search-box input[name=tags]"))
    end

    should "not navigate when text is selected" do
      page.execute_script("window.getSelection().selectAllChildren(document.body)")
      assert_not_navigated_after_swipe(dx: -200)
    end

    should "not navigate on screens wider than a phone" do
      page.driver.with_playwright_page { |playwright_page| playwright_page.viewport_size = { width: 1024, height: 915 } }
      visit posts_path(page: 2, limit: 1)

      assert_not_navigated_after_swipe(dx: -200)
    end

    should "not navigate when the page is pinch-zoomed" do
      pinch_zoom(2)
      assert_equal 2, page.evaluate_script("window.visualViewport.scale")

      assert_not_navigated_after_swipe(dx: -200)
    end

    should "allow pinch zooming and text selection" do
      assert_equal "pan-y pinch-zoom", page.evaluate_script("getComputedStyle(document.body).touchAction")
      assert_equal "auto", page.evaluate_script("getComputedStyle(document.body).userSelect")
    end

    # The browser's back button skips pages that navigated away without the user interacting with them. We can't press
    # the real back button here, so check that the browser counts the swipe as an interaction instead.
    should "count the swipe as a user interaction so the back button returns to this page" do
      # Running a script counts as an interaction, so record the state from a script that runs on page load instead.
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.add_init_script(script: <<~JS)
          window.addEventListener("pagehide", () => sessionStorage.setItem("interacted", navigator.userActivation.hasBeenActive));
        JS
      end
      visit posts_path(page: 2, limit: 1)

      swipe(dx: -200)
      assert_current_path(/page=3/)
      assert_equal "true", page.evaluate_script("sessionStorage.getItem('interacted')")
    end

    should "allow panning sideways when the page is pinch-zoomed" do
      pinch_zoom(2)

      swipe(dx: -150, duration: 0.5)
      assert_operator page.evaluate_script("window.visualViewport.offsetLeft"), :>, 0
    end

    should "allow panning sideways after tapping something that makes the page wider than the screen" do
      # Like tapping an image to view it at full size.
      page.execute_script(<<~JS)
        document.addEventListener("click", () => {
          document.querySelector("#page").insertAdjacentHTML("beforeend", "<div style='width: 200vw; height: 10px'></div>");
        }, { once: true });
      JS

      swipe(dx: 0, steps: 0)
      sleep 0.3
      swipe(dx: -150, duration: 0.5)
      assert_operator page.evaluate_script("window.visualViewport.offsetLeft"), :>, 0
    end

    should "not navigate when the user has disabled mobile gestures" do
      fast_signin(create(:user, disable_mobile_gestures: true))
      visit posts_path(page: 2, limit: 1)

      assert_not_navigated_after_swipe(dx: -200)
    end
  end

  context "On the post show page" do
    setup do
      # The post we open needs a real image. Plain test posts have no image file, and a broken image isn't shrunk to
      # fit the screen, so the page would scroll sideways and the browser would treat the swipe as a scroll.
      @posts = [
        create(:post, tag_string: "touhou"),
        create(:post_with_file, tag_string: "touhou"),
        create(:post, tag_string: "touhou"),
      ]
    end

    should "go to the next post in the search when swiping left" do
      visit post_path(@posts[1], q: "touhou")
      swipe(dx: -200)
      assert_current_path(post_path(@posts[0], q: "touhou"))
    end

    should "go to the previous post in the search when swiping right" do
      visit post_path(@posts[1], q: "touhou")
      swipe(dx: 200)
      assert_current_path(post_path(@posts[2], q: "touhou"))
    end

    should "scroll the list of child posts instead of navigating when swiping on it" do
      as(create(:user)) { create_list(:post, 6, parent: @posts[1], tag_string: "touhou") }
      visit post_path(@posts[1], q: "touhou")

      assert_not_navigated_after_swipe(dx: -200, from: center_of("#has-children-relationship-preview"))
      assert_operator page.evaluate_script("document.querySelector('#has-children-relationship-preview .posts-container').scrollLeft"), :>, 0
    end

    should "go to the next post in the pool when swiping left" do
      pool = as(create(:user)) { create(:pool, post_ids: @posts.map(&:id)) }
      visit post_path(@posts[1], q: "pool:#{pool.id}")
      swipe(dx: -200)
      assert_current_path(post_path(@posts[2], q: "pool:#{pool.id}"))
    end
  end

  context "On a video post" do
    setup do
      @post = create(:post_with_file, filename: "mp4/test-audio.mp4")
      visit post_path(@post)
      assert_selector "#image[data-state='ready']", wait: 10

      page.execute_script(<<~JS)
        document.querySelector("#image").scrollIntoView({ block: "center" });
        window.pointerEvents = [];
        for (const type of ["pointerup", "pointercancel"]) {
          document.addEventListener(type, () => window.pointerEvents.push(type), { capture: true });
        }
      JS
    end

    should "keep playing after scrolling the page from the playback slider" do
      find("#image").click if find("#image")["data-paused"] == "true"
      assert_selector "#image[data-paused='false']"

      scroll_from("#image .video-slider")

      assert_selector "#image[data-paused='false']"
    end

    should "stay paused after scrolling the page from the playback slider of a paused video" do
      find("#image").click if find("#image")["data-paused"] == "false"
      assert_selector "#image[data-paused='true']"

      scroll_from("#image .video-slider")
      assert_no_selector "#image[data-paused='false']", wait: 1

      # The shortcuts are ignored while the slider is being dragged.
      send_global_key(" ")
      assert_selector "#image[data-paused='false']"
    end

    should "respond to the mute shortcut after scrolling the page from the volume slider" do
      find("#image .volume-controls > div").click
      assert_selector "#image .volume-slider:not(.pointer-events-none)"

      scroll_from("#image .volume-slider")
      muted = find("#image")["data-muted"]
      send_global_key("m")

      assert_no_selector "#image[data-muted='#{muted}']"
    end
  end

  context "On a forum topic page" do
    setup do
      @user = create(:user)
      @topic = as(@user) { create(:forum_topic, creator: @user, original_post: build(:forum_post, creator: @user)) }
      as(@user) { create_list(:forum_post, 2, creator: @user, topic: @topic) }
    end

    should "go to the next page when swiping left" do
      visit forum_topic_path(@topic, page: 2, limit: 1)
      swipe(dx: -200)
      assert_current_path(/page=3/)
    end

    should "go to the previous page when swiping right" do
      visit forum_topic_path(@topic, page: 2, limit: 1)
      swipe(dx: 200)
      assert_current_path(/page=1/)
    end

    should "not navigate when the user has disabled mobile gestures" do
      fast_signin(create(:user, disable_mobile_gestures: true))
      visit forum_topic_path(@topic, page: 2, limit: 1)

      assert_not_navigated_after_swipe(dx: -200)
    end
  end
end
