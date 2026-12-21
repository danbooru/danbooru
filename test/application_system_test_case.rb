require "test_helper"
require "socket"
require "drb/unix"

Capybara.configure do |config|
  config.server = :puma, {
    Silent: true,
    silence_fork_callback_warning: true,
    Threads: "0:1",
    workers: 0,
  }
  config.server_host = "0.0.0.0"
  config.app_host = "http://#{Socket.ip_address_list.find { |address| address.ipv4? && !address.ipv4_loopback? }.ip_address}"
  config.always_include_port = true
  config.default_max_wait_time = 5
end

module IgnoreMissingDrbUnixSocket
  def close
    super
  rescue Errno::ENOENT
    # Another process/thread already removed the Unix socket.
  end
end

DRb::DRbUNIXSocket.prepend(IgnoreMissingDrbUnixSocket)

# Retry Capybara queries when Firefox loses an element because the page navigated. capybara-playwright-driver only
# retries Firefox's old error message, `error in channel "content::page"`, but newer versions name the channel after
# the frame, like `error in channel "content::152/206/4"`, and the page-level queries in `Browser` don't retry it at all.
# Remove this once https://github.com/YusukeIwaki/capybara-playwright-driver/pull/179 is released.
module RetryFirefoxAdoptNodeErrors
  private

  # Wraps queries on elements, in Capybara::Playwright::Node.
  def assert_element_not_stale(&)
    raise_adopt_node_errors_as_stale { super }
  end

  # Wraps queries on the page, in Capybara::Playwright::Browser.
  def assert_page_alive(**, &)
    raise_adopt_node_errors_as_stale { super }
  end

  def raise_adopt_node_errors_as_stale
    yield
  rescue Playwright::Error => e
    raise unless e.message.include?('exception while running method "adoptNode"')
    raise Capybara::Playwright::Node::StaleReferenceError, e.message
  end
end

Capybara::Playwright::Node.prepend(RetryFirefoxAdoptNodeErrors)
Capybara::Playwright::Browser.prepend(RetryFirefoxAdoptNodeErrors)

# Compile the packs before the parallel test workers are forked. Otherwise the first page visit in each worker waits for
# Webpack, which can take long enough for the test to time out on a fresh checkout, like in CI.
Shakapacker.compiler.compile or raise "Compiling the packs failed"

# The base class for system tests. Each test class calls `run_in` to say which browsers it runs in:
#
#   class CommentsSystemTest < ApplicationSystemTestCase
#     run_in :chromium, :firefox, :webkit
#
# This creates a subclass for each browser (CommentsSystemTest::Chromium, CommentsSystemTest::Firefox, and
# CommentsSystemTest::Webkit) that runs the tests, so `bin/rails test:system:firefox` can pick the tests for one
# browser with `-i '/::Firefox#/'`.
class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include SystemTestHelper

  PLAYWRIGHT_SERVER_URL = "ws://playwright:3000/"

  # The browsers that tests can run in, and the Playwright options for each one.
  BROWSERS = {
    chromium: { browser_type: :chromium },
    firefox: { browser_type: :firefox },
    webkit: { browser_type: :webkit },
    mobile_chromium: {
      browser_type: :chromium,
      viewport: { width: 412, height: 915 },
      deviceScaleFactor: 2.625,
      isMobile: true,
      hasTouch: true,
      userAgent: "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/153.0.8010.48 Mobile Safari/537.36",
    },
  }.freeze

  # The browsers given to `run_in`.
  class_attribute :browsers, default: []

  # The browser the tests run in ("Chromium", "Firefox", or "Webkit"). Only set in the subclasses created by `run_in`.
  class_attribute :browser_name

  # Run the tests in this class in each of the given browsers.
  #
  # @rbs *names: Symbol -- The keys of BROWSERS to run the tests in.
  def self.run_in(*names)
    self.browsers = names

    names.each do |name|
      const_set(name.to_s.camelize, Class.new(self) { driven_by_remote_browser(name) })
    end
  end

  # Only the subclasses created by `run_in` run tests. Raise an error for a test class that doesn't call `run_in`,
  # instead of silently running nothing.
  #
  # @rbs return: Array[String] -- The names of the test methods to run.
  def self.runnable_methods
    return super if browser_name.present?
    raise ArgumentError, "#{name} doesn't say which browsers to run its tests in. Add `run_in :chromium, :firefox, :webkit` to the class." if browsers.empty? && super.any?

    []
  end

  # Make Rails serve files to the playwright container
  setup do
    data_dir = Rails.public_path.join("data").tap { |dir| FileUtils.mkdir_p(dir) }
    @media_temp_dir = Dir.mktmpdir("danbooru-uploads-", data_dir)
    base_url = "#{Capybara.app_host}:#{Capybara.current_session.server.port}/data/#{File.basename(@media_temp_dir)}"
    Danbooru.config.stubs(:storage_manager).returns(StorageManager::Local.new(base_url: base_url, base_dir: @media_temp_dir))

    # Not deleted in teardown, because the browser can still be fetching a video after the test ends, and deleting the
    # file while the server is sending it raises an error that fails the next test.
    at_exit { FileUtils.rm_rf(@media_temp_dir) }
  end

  class_attribute :warmed_up_drivers, default: Set.new

  def self.playwright_server_up?
    uri = URI(PLAYWRIGHT_SERVER_URL)
    TCPSocket.new(uri.host, uri.port).close
    true
  rescue StandardError
    false
  end

  # The playwright container is optional (`bin/dev --profile test up playwright`), so skip instead of hard-crashing
  # when it isn't running. Fail in CI instead, so the tests can't pass without running.
  #
  # @rbs name: Symbol -- The key of the browser in BROWSERS.
  def self.driven_by_remote_browser(name)
    browser_type = BROWSERS.fetch(name)[:browser_type]
    page_options = BROWSERS.fetch(name).except(:browser_type)

    setup do
      next if ApplicationSystemTestCase.playwright_server_up?

      message = "The playwright server (#{PLAYWRIGHT_SERVER_URL}) is not reachable - run `bin/dev --profile test up playwright -d`"
      ENV["CI"].present? ? flunk(message) : skip(message)
    end

    driver_name = :"playwright_#{name}"

    # Warm up the worker by loading a page before the first test, to avoid the first test failing with a timeout on a
    # cold start. Also verify that the secure context option was enabled.
    setup do
      next if ApplicationSystemTestCase.warmed_up_drivers.include?(driver_name)

      visit posts_path
      unless browser_type == :webkit
        assert page.evaluate_script("window.isSecureContext"), "The app isn't a secure context in #{browser_name}. Recreate the playwright container with `bin/dev --profile test up playwright -d`, so it runs with `--unsafe`."
      end

      ApplicationSystemTestCase.warmed_up_drivers << driver_name
    end

    Capybara.register_driver(driver_name) do |app|
      Capybara::Playwright::Driver.new(
        app,
        browser_type: browser_type,
        browser_server_endpoint_url: "#{PLAYWRIGHT_SERVER_URL}?launch-options=#{CGI.escape(secure_origin_launch_options(browser_type).to_json)}",
        headless: true,
        viewport: { width: 1920, height: 1080 },
        **page_options,
      )
    end

    driven_by driver_name
    self.browser_name = browser_type.to_s.capitalize
  end

  # Make the browser treat the app as a secure context, like it is in production over HTTPS, so APIs like
  # `navigator.clipboard` work. The tests serve the app over `http://<LAN IP>`, which normally isn't secure. WebKit has
  # no option for this. This needs the playwright server to be started with `--unsafe`, or the options are ignored.
  # Chromium uses the full browser, because the default headless shell ignores the flag.
  #
  # Called when the driver is created, before Capybara starts the server, so it can pick the port for this test worker.
  # The port is below Linux's ephemeral range (32768-60999), so an outgoing connection can't take it first, and random
  # within a block of 1000 per worker, so other workers and checkouts are unlikely to pick it too.
  def self.secure_origin_launch_options(browser_type)
    Capybara.server_port ||= loop do
      port = 10_000 + (1000 * (ENV.fetch("DANBOORU_TEST_WORKER", 0).to_i % 20)) + rand(1000)
      break TCPServer.open("0.0.0.0", port) { port }
    rescue Errno::EADDRINUSE
      next
    end

    case browser_type
    in :chromium
      {
        channel: "chromium",
        args: [
          "--unsafely-treat-insecure-origin-as-secure=#{Capybara.app_host}:#{Capybara.server_port}",
          # Provide a fake camera and microphone, and turn on APIs that are off by default on Linux, for the Permissions-Policy test.
          "--use-fake-device-for-media-stream",
          "--enable-blink-features=SensorExtraClasses,WebBluetooth",
        ],
      }
    in :firefox
      {
        firefoxUserPrefs: {
          "dom.securecontext.allowlist" => URI(Capybara.app_host).host,
          # Otherwise Firefox thinks forms on the now-secure page are submitted to an insecure `http://` URL, and blocks
          # the page with a warning dialog that Playwright can't see or dismiss.
          "security.warn_submit_secure_to_insecure" => false,
        },
      }
    in :webkit
      {}
    end
  end
end
