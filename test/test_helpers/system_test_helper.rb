module SystemTestHelper
  extend ActiveSupport::Concern

  # Skip a test that uses the clipboard in WebKit.
  def skip_without_clipboard
    skip "WebKit has no clipboard API, because it can't treat the app as a secure context" if browser_name == "Webkit"
  end

  # Read the browser's clipboard. Only works in Chrome and Firefox, where the app is a secure context.
  def clipboard_text
    page.driver.with_playwright_page { |playwright_page| playwright_page.context.grant_permissions(["clipboard-read"]) } if browser_name == "Chromium"
    page.evaluate_script("navigator.clipboard.readText()")
  end

  # @rbs value: String | Regexp -- exact string to match, or a pattern to match against.
  def assert_clipboard(value)
    if value.is_a?(Regexp)
      assert_match value, clipboard_text
    else
      assert_equal value, clipboard_text
    end
  end

  # Use Cloudflare Turnstile's test keys for a visible captcha that always passes. Call this before `visit`.
  # @see https://developers.cloudflare.com/turnstile/troubleshooting/testing/
  def stub_captcha
    Danbooru.config.stubs(:captcha_site_key).returns("1x00000000000000000000AA")
    Danbooru.config.stubs(:captcha_secret_key).returns("1x0000000000000000000000000000000AA")
  end

  # Wait for the captcha on the current page to be solved. Turnstile fills in a hidden field with a token when it's solved.
  def wait_for_captcha
    token = find("input[name='cf-turnstile-response']", visible: false)
    page.document.synchronize { token.value.present? or raise Capybara::ExpectationNotMet, "The captcha wasn't solved" }
  end

  # Intercept the browser's requests to a URL, and return a fake response instead of sending them to the server.
  # @rbs url: String -- a glob matching the full URL, e.g. "**/uploads.json".
  # @rbs times: Integer? -- how many requests to intercept before letting the rest through, or nil for all of them.
  # @rbs **response: untyped -- the response to return, e.g. `status: 500, body: ""`.
  # @rbs &: ? (Playwright::Route route) -> void -- given the request, to `abort`, `continue`, or `fulfill` yourself
  #   instead.
  def stub_browser_request(url, times: nil, **response)
    handler = ->(route, _request) { block_given? ? yield(route) : route.fulfill(**response) }
    page.driver.with_playwright_page { |playwright_page| playwright_page.route(url, handler, times: times) }
  end

  # Record Content-Security-Policy violations on every page visited after this. Call this before `visit`.
  def record_csp_violations
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.context.add_init_script(script: <<~JS)
        window.__cspViolations = [];
        document.addEventListener("securitypolicyviolation", (e) => {
          window.__cspViolations.push(`${e.effectiveDirective} blocked ${e.blockedURI}`);
        });
      JS
    end
  end

  # Assert the current page hasn't violated its Content-Security-Policy. Violations are reported asynchronously, so
  # call this after waiting for whatever might be blocked to load. This requires `record_csp_violations` above to
  # have been run before visiting the page.
  def assert_no_csp_violations
    violations = page.evaluate_script("window.__cspViolations")

    assert_not_nil(violations, "CSP violations weren't recorded; call `record_csp_violations` before visiting the page")
    assert_equal([], violations, "The page violated its Content-Security-Policy")
  end

  # Assert the block doesn't change the URL, e.g. by following a `href="#"` link whose click handler didn't call preventDefault().
  def assert_no_navigation
    url = page.evaluate_script("location.href")
    yield
    assert_equal(url, page.evaluate_script("location.href"))
  end

  # @rbs text: (String | Regexp)? -- exact string to match, a pattern to match against, or nil to just check the notice
  #   is showing.
  def assert_notice(text = nil)
    return assert_selector "#notice span.prose" if text.nil?

    if text.is_a?(Regexp)
      assert_selector "#notice span.prose", text: text
    else
      assert_selector "#notice span.prose", text: text, exact_text: true
    end
  end

  # Log in as the given user, without going through the login form.
  # @rbs user: User -- the user to log in as, or a fresh one if omitted.
  # @rbs reauthenticate: bool -- if true, also confirm the password so the user can access pages that use
  #   `requires_reauthentication`.
  def fast_signin(user = create(:user), reauthenticate: false)
    session = ActionDispatch::Integration::Session.new(Rails.application)
    session.post session_path, params: { session: { name: user.name, password: user.password }}
    raise "login as #{user.name} failed (#{session.response.status})" unless session.response.redirect?

    if reauthenticate
      session.post reauthenticate_session_path, params: { session: { password: user.password }}
      raise "reauthentication as #{user.name} failed (#{session.response.status})" unless session.response.redirect?
    end

    name, value = session.response.headers["Set-Cookie"].split(";").first.split("=", 2)
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.context.add_cookies([{ name: name, value: value, domain: URI(Capybara.app_host).host, path: "/" }])
    end
  end

  # Turn a beta feature on or off, like the user toggling it in the Beta tab of their settings.
  # @rbs name: String -- the name of the beta feature, e.g. "colored_tag_input".
  # @rbs enabled: bool -- whether to turn the feature on or off.
  def set_beta_feature(name, enabled)
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.context.add_cookies([{ name: BetaFeature.find(name).cookie_name, value: enabled.to_s, domain: URI(Capybara.app_host).host, path: "/" }])
    end
  end

  # Send a key press to whatever is currently focused in the page (the <body>, by default).
  # @rbs key: String -- the key to send, e.g. "Escape".
  def send_global_key(key)
    page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.press(key) }
  end

  # The key the current page uses for "mod" shortcuts: Cmd if the browser says it's on macOS, like WebKit does, and
  # Ctrl elsewhere. Capitalize it for Playwright's key names, e.g. `send_global_key("#{mod_key.capitalize}+p")`.
  #
  # @rbs return: Symbol -- :meta or :control
  def mod_key
    page.evaluate_script("Danbooru.Shortcuts.isMac") ? :meta : :control
  end

  # Use a Mac user agent in Javascript for pages loaded after this, so they use Mac keyboard shortcuts.
  def emulate_mac
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.context.add_init_script(script: <<~JS)
        Object.defineProperty(navigator, "userAgent", { get: () => "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36" });
      JS
    end
  end

  # Record the IDs of clicked links instead of following them. Read them with `clicked_links`.
  def record_clicks
    page.execute_script(<<~JS)
      window.clicked = [];
      window.addEventListener("click", event => {
        window.clicked.push(event.target.closest("a")?.id);
        event.preventDefault();
        event.stopImmediatePropagation();
      }, true);
    JS
  end

  # The IDs of the links clicked since `record_clicks`.
  def clicked_links #: Array[String?]
    page.evaluate_script("window.clicked")
  end

  # Send a keydown event to the page, to simulate key presses the browser can't make itself, like on other keyboard
  # layouts.
  # @rbs target: Capybara::Node::Element? -- the element to dispatch the event on, or the body by default.
  # @rbs key_code: Integer? -- the keyCode to set after creating the event.
  # @rbs **event: untyped -- the event's properties, e.g. `key: "в", code: "KeyD"` for the D key on a Russian keyboard.
  # @rbs return: bool -- false if the event was canceled.
  def send_keydown(target = nil, key_code: nil, **event)
    page.evaluate_script(<<~JS, target, event, key_code)
      (() => {
        const target = arguments[0] || document.body;
        const event = new KeyboardEvent("keydown", { bubbles: true, cancelable: true, ...arguments[1] });
        if (arguments[2] !== null) Object.defineProperty(event, "keyCode", { value: arguments[2] });
        return target.dispatchEvent(event);
      })()
    JS
  end

  # @rbs element: Capybara::Node::Element -- the element to click, e.g. from `find`.
  # @rbs message: String? -- the expected confirm message, or nil to accept any.
  def click_and_accept_confirm(element, message = nil)
    accept_confirm(message) { element.native.click(noWaitAfter: true) }
  end

  # @rbs selector: String
  def assert_visible(selector, **options)
    assert_selector selector, visible: :visible, **options
  end

  # @rbs selector: String
  def assert_hidden(selector, **options)
    assert_selector selector, visible: :hidden, **options
  end

  # @rbs post: Post
  def post_selector(post)
    ".post-preview[data-id='#{post.id}']"
  end

  # @rbs selector: String -- a CSS selector for the field.
  # @rbs text: String -- the text to type into the field.
  def autocomplete(selector, text)
    field = find(selector)
    field.set("")
    field.send_keys(text)
    field
  end

  # Check that all the autocomplete results we expect from typing something are actually shown.
  # @rbs expected_results: Array[String] -- the autocomplete values expected to be shown.
  # @rbs text: String -- the text to type into the field.
  # @rbs selector: String -- a CSS selector for the field.
  def assert_autocomplete_results(expected_results, text, selector:)
    autocomplete(selector, text)

    assert_selector "ul.ui-autocomplete li", count: expected_results.size

    expected_results.each do |result|
      assert_selector "li[data-autocomplete-value='#{result}']", count: 1
    end
  end

  # Check that typing text shows the "No results" autocomplete item.
  # @param text [String] the text to type into the field.
  # @param selector [String] a CSS selector for the field.
  def assert_no_autocomplete_results(text, selector: "#tags")
    autocomplete(selector, text)
    assert_selector "ul.ui-autocomplete li", text: "No results", exact_text: true, count: 1
  end

  # Check that the text inserted after clicking the first autocomplete result equals what's expected.
  # @rbs expected_result: String -- the field's value after clicking the first autocomplete result.
  # @rbs text: String -- the text to type into the field.
  # @rbs selector: String -- a CSS selector for the field.
  def assert_clicked_autocomplete_equals(expected_result, text, selector: "#tags")
    field = autocomplete(selector, text)

    # Wait for the searches for the earlier characters to finish, so we don't click a result that's about to be replaced.
    assert_not_matches_css field, ".ui-autocomplete-loading"
    first("ul.ui-autocomplete li").click(noWaitAfter: true)
    assert_equal(expected_result, field.value)
  end

  # Visit a page, and wait for its ready handlers to bind keys and clicks. Alpine starts in the last one.
  # @rbs path: String
  def visit(path)
    super
    page.driver.with_playwright_page { |playwright_page| playwright_page.wait_for_function("() => window.Alpine?._initialized", timeout: 15_000) }
  end

  # Visit a page, only reloading if we're not already there.
  # @rbs path: String
  def visit_without_reloading(path)
    visit path unless current_path == path
  end
end
