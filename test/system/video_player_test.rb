require "application_system_test_case"

class VideoComponentSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  def main_video
    find("#image")
  end

  def embed_videos
    all(".dtext-media-embed .video-component").to_a
  end

  # Hover an element and wait for the browser to actually register the :hover state, since sending a global key press
  # right after `hover` isn't synchronized with it the way a normal Capybara action would be.
  def hover_and_wait(element)
    element.hover
    element.assert_matches_selector(:css, ":hover", wait: 5)
  end

  def playback_time
    page.evaluate_script("parseFloat(document.querySelector('#image .video-slider').value)")
  end

  # Returns a hash of the frame the ugoira is showing.
  def canvas_image
    Digest::MD5.hexdigest(page.evaluate_script("document.querySelector('#image canvas').toDataURL()"))
  end

  def switch_quality(name)
    hover_and_wait(main_video)
    main_video.find(".popup-menu-button").click
    click_link name
  end

  # Make ugoira downloads wait until `window.releaseDownloads()` is called.
  def hold_ugoira_downloads
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.add_init_script(script: <<~JS)
        const originalFetch = window.fetch;
        const released = new Promise(resolve => window.releaseDownloads = resolve);
        window.fetch = async (url, ...args) => {
          if (String(url).includes(".zip")) { await released; }
          return originalFetch(url, ...args);
        };
      JS
    end
  end

  context "Video Player:" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @post = create(:post_with_file, filename: "webm/test-audio.webm", tag_string: "1girl solo")
      # Not a video with audio, because WebKit sometimes resumes those by itself when they're paused right as they loop.
      @embed_post1 = create(:post_with_file, filename: "webm/test-yuv420p10le-vp9.webm", tag_string: "1boy solo")
      @embed_post2 = create(:post_with_file, filename: "webm/test-512x512.webm", tag_string: "2girls")

      create(:comment, creator: @user, post: @post, body: "!post ##{@embed_post1.id}")
      create(:comment, creator: @user, post: @post, body: "!post ##{@embed_post2.id}")

      visit post_path(@post)

      assert_selector "#image[data-state='ready']", wait: 10
      assert_selector ".dtext-media-embed .video-component", count: 2

      assert_selector ".dtext-media-embed .video-component[data-paused='false']", count: 2
    end

    should "load and play the video file" do
      assert_selector "#image video.video-variant"

      main_video.click if main_video["data-paused"] == "true"
      assert_selector "#image[data-paused='false']"
    end

    should "respond to the play/pause, seek, playback rate, volume, and mute shortcuts, even with other videos embedded on the page" do
      # Start from a known, paused state
      send_global_key(" ") if main_video["data-paused"] == "false"
      assert_selector "#image[data-paused='true']"

      # The number keys seek to a percentage of the video's duration. Test seeking before playing the video, because WebKit
      # can drop a seek made right after pausing.
      send_global_key("5")
      duration = main_video.find(".video-slider")["max"].to_f
      page.document.synchronize { (main_video.find(".video-slider").value.to_f - (duration * 0.5)).abs < 0.1 or raise Capybara::ExpectationNotMet, "The 5 key didn't seek to 50%" }

      send_global_key("0")
      page.document.synchronize { main_video.find(".video-slider").value.to_f < 0.1 or raise Capybara::ExpectationNotMet, "The 0 key didn't seek to the start" }

      # The arrow keys seek forward/backward by 1% of the duration.
      time_before = main_video.find(".video-slider").value.to_f
      send_global_key("ArrowRight")
      page.document.synchronize { main_video.find(".video-slider").value.to_f > time_before or raise Capybara::ExpectationNotMet, "The right arrow didn't seek forward" }

      time_before = main_video.find(".video-slider").value.to_f
      send_global_key("ArrowLeft")
      page.document.synchronize { main_video.find(".video-slider").value.to_f < time_before or raise Capybara::ExpectationNotMet, "The left arrow didn't seek backward" }

      send_global_key(" ")
      assert_selector "#image[data-paused='false']"

      send_global_key(" ")
      assert_selector "#image[data-paused='true']"

      # < and > change the playback rate.
      assert_selector "#image[data-playback-rate='1']"
      send_global_key("<")
      assert_selector "#image[data-playback-rate='0.75']"
      send_global_key(">")
      send_global_key(">")
      assert_selector "#image[data-playback-rate='1.25']"

      # Up/down arrows change the volume, and m toggles mute.
      assert_selector "#image[data-muted='false']"
      send_global_key("ArrowDown")
      page.document.synchronize { (find("#image")["data-volume"].to_f - 0.9).abs < 0.02 or raise Capybara::ExpectationNotMet, "The down arrow didn't lower the volume" }

      send_global_key("ArrowUp")
      page.document.synchronize { (find("#image")["data-volume"].to_f - 1.0).abs < 0.02 or raise Capybara::ExpectationNotMet, "The up arrow didn't raise the volume" }

      # check that muting works
      send_global_key("m")
      assert_selector "#image[data-muted='true']"
      send_global_key("m")
      assert_selector "#image[data-muted='false']"
    end

    should "set the volume to 100% when given a value that isn't a number" do
      send_global_key("ArrowDown")
      assert_selector("#image") { (it["data-volume"].to_f - 0.9).abs < 0.02 }

      page.execute_script("Alpine.$data(document.querySelector('#image')).player.volume = 'loud'")
      assert_selector("#image") { (it["data-volume"].to_f - 1.0).abs < 0.02 }
    end

    should "be unmuted when raising the volume with the up arrow" do
      send_global_key("m")
      assert_selector "#image[data-muted='true']"

      send_global_key("ArrowUp")
      assert_selector "#image[data-muted='false']"
    end

    should "lower the volume when scrolling down over the volume button" do
      hover_and_wait(main_video)
      hover_and_wait(main_video.find(".volume-controls"))
      page.driver.with_playwright_page { |playwright_page| playwright_page.mouse.wheel(0, 100) }

      assert_selector("#image") { (it["data-volume"].to_f - 0.9).abs < 0.02 }
    end

    should "be paused while the tab is hidden if it's muted" do
      # Start muted, because browsers only autoplay videos with sound when they're muted.
      page.execute_script("localStorage.setItem('video.muted', 'true')")
      visit post_path(@post)
      assert_selector "#image[data-state='ready'][data-paused='false']", wait: 10

      page.execute_script("Object.defineProperty(document, 'hidden', { value: true, configurable: true }); document.dispatchEvent(new Event('visibilitychange'))")
      assert_selector "#image[data-paused='true']"

      page.execute_script("Object.defineProperty(document, 'hidden', { value: false, configurable: true }); document.dispatchEvent(new Event('visibilitychange'))")
      assert_selector "#image[data-paused='false']"
    end

    should "start at the time in the URL when the browser blocks autoplay" do
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.add_init_script(script: "HTMLMediaElement.prototype.play = () => Promise.reject(new DOMException('Blocked', 'NotAllowedError'))")
      end
      visit post_path(@post, time: 0.5)

      assert_selector "#image[data-state='ready'][data-paused='true']", wait: 10
      assert_equal 0.5, playback_time
      assert_equal 0.5, page.evaluate_script("document.querySelector('#image video').currentTime")
    end

    should "not mute other videos after showing an embedded video" do
      visit post_path(@post)

      assert_selector "#image[data-muted='false']"
    end

    should "remember when the user mutes an embedded video" do
      # The other embedded videos have no sound, so they can't be unmuted.
      embed_post = create(:post_with_file, filename: "mp4/test-audio.mp4")
      create(:comment, creator: @user, post: @post, body: "!post ##{embed_post.id}")
      visit post_path(@post)

      embed = find(".dtext-media-embed[data-id='#{embed_post.id}'] .video-component")
      hover_and_wait(embed)
      send_global_key("m")
      embed.assert_matches_selector(:css, "[data-muted='false']")
      send_global_key("m")
      embed.assert_matches_selector(:css, "[data-muted='true']")

      visit post_path(@post)

      assert_selector "#image[data-muted='true']"
    end

    should "say the video couldn't be downloaded when the file returns an HTTP error" do
      skip "Playwright doesn't intercept Firefox's video requests" if browser_name == "Firefox"

      page.driver.with_playwright_page do |playwright_page|
        playwright_page.route("**/*.webm", ->(route, _request) { route.fulfill(status: 403, contentType: "text/html", body: "<p>Rate limited</p>") })
      end

      visit post_path(@post)

      assert_selector "#image[data-state='error']", wait: 10
      main_video.assert_text "The video couldn't be downloaded."
    end

    should "respond to shortcuts while a video slider is focused" do
      # Pause the video, so the controls are visible and the time only changes when the shortcut seeks.
      send_global_key(" ") if main_video["data-paused"] == "false"
      assert_selector "#image[data-paused='true']"
      send_global_key("0")
      slider = main_video.find(".video-slider") { |s| s.value.to_f < 0.1 }
      slider.evaluate_script("this.focus()")
      # The browser's own arrow key handling moves the slider by the same amount, so check that the shortcut cancelled it.
      slider.evaluate_script("this.addEventListener('keydown', e => { this.dataset.defaultPrevented = e.defaultPrevented })")

      slider.send_keys(:right)

      main_video.assert_selector(".video-slider[data-default-prevented='true']") { |s| s.value.to_f > 0 }
    end

    should "toggle a focused checkbox with space while the mouse isn't over a video" do
      fast_signin @user
      visit post_path(@post)
      assert_selector "#image[data-state='ready']", wait: 10
      find(".new-comment .expand-comment-response").click
      checkbox = find_field("No bump")
      hover_and_wait(find("#nav"))
      checkbox.evaluate_script("this.focus({ preventScroll: true })")

      send_global_key("Space")

      assert_equal true, checkbox.checked?
    end

    should "seek a hovered embedded video with the arrow keys instead of going to the next page" do
      visit comments_path(group_by: "comment", limit: 1)
      embed = find(".dtext-media-embed .video-component")
      assert_selector ".dtext-media-embed .video-component[data-paused='false']"
      hover_and_wait(embed)
      send_global_key("0")
      record_clicks

      send_global_key("ArrowRight")

      embed.assert_selector(".video-slider") { |slider| slider.value.to_f > 0 }
      assert_equal [], clicked_links
    end

    should "mute with the M key on non-Latin keyboard layouts" do
      assert_selector "#image[data-muted='false']"

      # On a Russian keyboard, the M key types "ь".
      send_keydown(key: "ь", code: "KeyM")

      assert_selector "#image[data-muted='true']"
    end

    should "add the post to a favorite group with the number keys instead of seeking while the favorite group dialog is open" do
      favgroup = create(:favorite_group, creator: @user)
      fast_signin @user
      # Start muted, because browsers only autoplay videos with sound when they're muted.
      page.execute_script("localStorage.setItem('video.muted', 'true')")
      visit post_path(@post)
      assert_selector "#image[data-state='ready']", wait: 10
      # Wait for autoplay to start, so it doesn't start playing again right after the video is paused.
      assert_selector "#image[data-paused='false']"
      send_global_key(" ")
      assert_selector "#image[data-paused='true']"
      # Don't seek to a known time first: WebKit can drop a seek made right after pausing.
      paused_time = main_video.find(".video-slider", visible: :all).value.to_f

      click_link "Add to fav group"
      assert_link favgroup.pretty_name
      send_global_key("1")

      assert_selector "#notice", text: "Added post to favorite group #{favgroup.pretty_name}"
      assert_equal [@post.id], favgroup.reload.post_ids
      assert_equal paused_time, main_video.find(".video-slider", visible: :all).value.to_f
    end

    should "show the keyboard shortcuts popup when hovering the help button" do
      assert_no_selector "#image .shortcuts-popup", visible: true

      # Hover the video first so the (normally hidden) controls bar, and the help button inside it, become visible.
      hover_and_wait(main_video)
      hover_and_wait(main_video.find(".shortcuts-help"))
      assert_selector "#image .shortcuts-popup", visible: true, text: "Play/Pause"

      # Move away from the help button, but stay over the video, so the controls bar itself doesn't fade out.
      hover_and_wait(main_video)
      assert_no_selector "#image .shortcuts-popup", visible: true
    end

    should "apply the shortcut to the hovered embed instead of the main video" do
      embed_selector = ".dtext-media-embed[data-id='#{@embed_post1.id}'] .video-component"
      other_embed_selector = ".dtext-media-embed[data-id='#{@embed_post2.id}'] .video-component"

      main_paused_before = main_video["data-paused"]
      main_paused_after = (main_paused_before == "true") ? "false" : "true"
      assert_selector "#{embed_selector}[data-paused='false']"
      assert_selector "#{other_embed_selector}[data-paused='false']"

      hover_and_wait(find(embed_selector))
      send_global_key(" ")

      assert_selector "#{embed_selector}[data-paused='true']", wait: 5 # hovering the embed should let the space bar pause it
      assert_selector "#image[data-paused='#{main_paused_before}']", wait: 5 # the main video shouldn't react to the shortcut while an embed is hovered
      assert_selector "#{other_embed_selector}[data-paused='false']", wait: 5 # the non-hovered embed shouldn't be affected

      # Un-hover the embed and confirm that the shortcut now applies to the main video again.
      find("body").hover
      find(embed_selector).assert_not_matches_selector(:css, ":hover", wait: 5)
      send_global_key(" ")

      assert_selector "#image[data-paused='#{main_paused_after}']", wait: 5 # the shortcut should apply to the main video once no embed is hovered
      assert_selector "#{embed_selector}[data-paused='true']", wait: 5 # the embed should stay paused
    end
  end

  context "A ugoira" do
    setup do
      @post = create(:post_with_file, filename: "ugoira/ugoira-95239241-danbooru.zip")
    end

    should "show the last frame when dragging the playback slider to the end" do
      visit post_path(@post, size: "original")
      assert_selector "#image[data-state='ready']", wait: 10
      send_global_key(" ") if main_video["data-paused"] == "false"
      assert_selector "#image[data-paused='true']"
      send_global_key("0")
      first_frame = canvas_image

      hover_and_wait(main_video)
      slider = page.evaluate_script("document.querySelector('#image .video-slider').getBoundingClientRect().toJSON()")
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.mouse.move(slider["left"] + 5, slider["top"] + (slider["height"] / 2))
        playwright_page.mouse.down
        playwright_page.mouse.move(slider["right"] + 20, slider["top"] + (slider["height"] / 2))
        playwright_page.mouse.up
      end
      assert_in_delta 1.7, playback_time, 0.001
      end_frame = canvas_image

      send_global_key("ArrowLeft")
      assert_in_delta 1.683, playback_time, 0.001
      assert_equal canvas_image, end_frame
      assert_not_equal first_frame, end_frame
    end

    should "say the ugoira couldn't be downloaded when the file returns an HTTP error" do
      page.driver.with_playwright_page do |playwright_page|
        playwright_page.route("**/*.zip", ->(route, _request) { route.fulfill(status: 403, contentType: "text/html", body: "<p>Rate limited</p>") })
      end

      visit post_path(@post, size: "original")

      assert_selector "#image[data-state='error']", wait: 10
      main_video.assert_text "The video couldn't be downloaded."
    end

    should "pause when clicking the ugoira while it's loading" do
      hold_ugoira_downloads
      visit post_path(@post, size: "original")
      assert_selector "#image[data-state='loading'][data-paused='false']"

      main_video.find("canvas").click

      assert_selector "#image[data-paused='true']"
    end

    should "start at the time in the URL after the frames load slowly" do
      hold_ugoira_downloads
      visit post_path(@post, size: "original", time: 1.2)
      assert_selector "#image[data-paused='false']"
      sleep 0.5
      assert_in_delta 1.2, playback_time, 0.001

      send_global_key(" ")
      assert_selector "#image[data-paused='true']"
      page.execute_script("window.releaseDownloads()")
      assert_selector "#image[data-state='ready']", wait: 10
      page.document.synchronize { page.evaluate_script("document.querySelector('#image').videoPlayer.video.readyState") == 4 or raise Capybara::ExpectationNotMet, "The ugoira didn't load" }
      assert_in_delta 1.2, playback_time, 0.001
      start_frame = canvas_image

      send_global_key("0")
      assert_not_equal canvas_image, start_frame
      send_global_key("7") # 1.19 seconds, in the same frame as 1.2 seconds
      assert_equal canvas_image, start_frame
    end

    should "keep the current time when switching from the sample to the original while paused" do
      visit post_path(@post, size: "large")
      assert_selector "#image[data-state='ready']", wait: 10
      send_global_key(" ") if main_video["data-paused"] == "false"
      assert_selector "#image[data-paused='true']"
      send_global_key("5")
      assert_in_delta 0.85, playback_time, 0.001

      switch_quality("Original")
      assert_selector "#image canvas"
      assert_selector "#image[data-state='ready']", wait: 10

      assert_selector "#image[data-paused='true']"
      assert_in_delta 0.85, playback_time, 0.001
    end

    should "keep the current time when the sample is reloaded before it finishes loading" do
      visit post_path(@post, size: "large")
      assert_selector "#image[data-state='ready']", wait: 10
      send_global_key(" ") if main_video["data-paused"] == "false"
      assert_selector "#image[data-paused='true']"
      send_global_key("5")
      assert_in_delta 0.85, playback_time, 0.001

      # Switching back to a sample that's still loading reloads it like this.
      reloaded = page.evaluate_async_script(<<~JS)
        const [done] = arguments;
        const player = document.querySelector("#image").videoPlayer;
        player.video.video.addEventListener("loadeddata", () => done(true), { once: true });
        player.video.load();
        player.video.currentTime = player.currentTime;
      JS
      assert reloaded
      assert_in_delta 0.85, playback_time, 0.001
      assert_in_delta 0.85, page.evaluate_script("document.querySelector('#image video').currentTime"), 0.001
    end

    should "keep the current time when switching from the sample to the original while playing" do
      visit post_path(@post, size: "large")
      # Start muted, because some browsers only autoplay muted videos.
      page.execute_script("localStorage.setItem('video.muted', 'true')")
      visit post_path(@post, size: "large")
      assert_selector "#image[data-state='ready']", wait: 10
      # Wait for autoplay to start, so it doesn't start playing again right after the video is paused.
      assert_selector "#image[data-paused='false']"
      # Play slowly, so the video doesn't loop before the quality is switched. Pause it first, because WebKit can freeze the
      # video when its speed is changed while it's playing.
      send_global_key(" ")
      assert_selector "#image[data-paused='true']"
      3.times { send_global_key("<") }
      assert_selector "#image[data-playback-rate='0.25']"
      send_global_key("2")
      send_global_key(" ")
      assert_selector "#image[data-paused='false']"

      page.execute_script(<<~JS)
        const image = document.querySelector("#image");
        image.querySelector("video").addEventListener("pause", event => window.sampleTime = event.target.currentTime);
        image.querySelector("canvas").addEventListener("timeupdate", () => {
          if (!image.videoPlayer.paused) { window.originalTime ??= image.videoPlayer.video.currentTime; }
        });
      JS
      switch_quality("Original")
      page.document.synchronize { page.evaluate_script("window.originalTime") or raise Capybara::ExpectationNotMet, "The original didn't play" }

      assert_selector "#image[data-paused='false']"
      assert_in_delta page.evaluate_script("window.sampleTime"), page.evaluate_script("window.originalTime"), 0.1
    end
  end

  context "A ugoira with a missing WebM sample" do
    setup do
      @post = create(:post_with_file, filename: "ugoira/ugoira-95239241-danbooru.zip")
      samples = Dir.glob("#{@media_temp_dir}/**/*.webm")
      assert_equal 1, samples.size
      File.delete(samples.first)
    end

    should "only show the error after switching to the sample" do
      visit post_path(@post, size: "original")
      page.document.synchronize { page.evaluate_script("document.querySelector('#image video').error !== null") or raise Capybara::ExpectationNotMet, "The sample didn't fail to load" }

      assert_selector "#image[data-quality='original'][data-state='ready']"

      switch_quality("WebM")

      assert_selector "#image[data-state='error'] .video-component-error-message"
    end

    should "show the error when the sample is selected" do
      visit post_path(@post, size: "large")

      assert_selector "#image[data-quality='sample'][data-state='error'] .video-component-error-message"
    end
  end
end
