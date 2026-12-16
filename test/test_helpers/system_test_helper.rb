module SystemTestHelper
  extend ActiveSupport::Concern

  # Read the browser's clipboard. Only works in Chrome and Firefox, where the app is a secure context.
  def clipboard_text
    page.driver.with_playwright_page { |playwright_page| playwright_page.context.grant_permissions(["clipboard-read"]) } if browser_name == "Chromium"
    page.evaluate_script("navigator.clipboard.readText()")
  end

  # @param value [String, Regexp] exact string to match, or a pattern to match against.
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
  # @param url [String] a glob matching the full URL, e.g. "**/uploads.json".
  # @param times [Integer, nil] how many requests to intercept before letting the rest through, or nil for all of them.
  # @param response [Hash] the response to return, e.g. `status: 500, body: ""`.
  # @yieldparam route [Playwright::Route] the request, to `abort`, `continue`, or `fulfill` yourself instead.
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

  # @param text [String, Regexp, nil] exact string to match, a pattern to match against, or nil to just check the notice is showing.
  def assert_notice(text = nil)
    return assert_selector "#notice span.prose" if text.nil?

    if text.is_a?(Regexp)
      assert_selector "#notice span.prose", text: text
    else
      assert_selector "#notice span.prose", text: text, exact_text: true
    end
  end

  # @param name [String] the username.
  # @param password [String] the password.
  def signup(name, password: "password")
    visit new_user_path
    fill_in "Username", with: name
    fill_in "Password", with: password
    fill_in "Confirm password", with: password
    click_button "Sign up"

    assert_no_link "Login"
  end

  # @param user [User] the user to log in as, or a fresh one if omitted.
  def signin(user = create(:user))
    visit new_session_path
    fill_in "Name", with: user.name
    fill_in "Password", with: user.password
    click_button "Login"

    assert_no_link "Login"
  end

  # Log in as the given user, without going through the login form.
  # @param user [User] the user to log in as, or a fresh one if omitted.
  # @param reauthenticate [Boolean] if true, also confirm the password so the user can access pages that use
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
  # @param name [String] the name of the beta feature, e.g. "colored_tag_input".
  # @param enabled [Boolean] whether to turn the feature on or off.
  def set_beta_feature(name, enabled)
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.context.add_cookies([{ name: BetaFeature.find(name).cookie_name, value: enabled.to_s, domain: URI(Capybara.app_host).host, path: "/" }])
    end
  end

  # Send a key press to whatever is currently focused in the page (the <body>, by default).
  # @param key [String] the key to send, e.g. "Escape".
  def send_global_key(key)
    page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.press(key) }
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

  # @return [Array<String, nil>] the IDs of the links clicked since `record_clicks`.
  def clicked_links
    page.evaluate_script("window.clicked")
  end

  # Send a keydown event to the page, to simulate key presses the browser can't make itself, like on other keyboard
  # layouts.
  # @param target [Capybara::Node::Element, nil] the element to dispatch the event on, or the body by default.
  # @param key_code [Integer, nil] the keyCode to set after creating the event.
  # @param event [Hash] the event's properties, e.g. `key: "в", code: "KeyD"` for the D key on a Russian keyboard.
  # @return [Boolean] false if the event was canceled.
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

  # @param element [Capybara::Node::Element] the element to click, e.g. from `find`.
  # @param message [String, nil] the expected confirm message, or nil to accept any.
  def click_and_accept_confirm(element, message = nil)
    accept_confirm(message) { element.native.click(noWaitAfter: true) }
  end

  # @param selector [String] a CSS selector for the element.
  def assert_visible(selector, **options)
    assert_selector selector, visible: :visible, **options
  end

  # @param selector [String] a CSS selector for the element.
  def assert_hidden(selector, **options)
    assert_selector selector, visible: :hidden, **options
  end

  # @param post [Post] the post.
  def post_selector(post)
    ".post-preview[data-id='#{post.id}']"
  end

  # @param selector [String] a CSS selector for the field.
  # @param text [String] the text to type into the field.
  def autocomplete(selector, text)
    field = find(selector)
    field.set("")
    field.send_keys(text)
    field
  end

  # Check that all the autocomplete results we expect from typing something are actually shown.
  # @param expected_results [Array<String>] the autocomplete values expected to be shown.
  # @param text [String] the text to type into the field.
  # @param selector [String] a CSS selector for the field.
  def assert_autocomplete_results(expected_results, text, selector:)
    autocomplete(selector, text)

    assert_selector "ul.ui-autocomplete li", count: expected_results.size
    expected_results.each do |result|
      assert_selector "li[data-autocomplete-value='#{result}']", count: 1
    end
  end

  # Check that the text inserted after clicking the first autocomplete result equals what's expected.
  # @param expected_result [String] the field's value after clicking the first autocomplete result.
  # @param text [String] the text to type into the field.
  # @param selector [String] a CSS selector for the field.
  def assert_clicked_autocomplete_equals(expected_result, text, selector: "#tags")
    field = autocomplete(selector, text)

    # Wait for the searches for the earlier characters to finish, so we don't click a result that's about to be replaced.
    assert_not_matches_css field, ".ui-autocomplete-loading"
    first("ul.ui-autocomplete li").click(noWaitAfter: true)
    assert_equal(expected_result, field.value)
  end

  # Visit a page, only reloading if we're not already there.
  # @param path [String] the path to visit.
  def visit_without_reloading(path)
    visit path unless current_path == path
  end
end
