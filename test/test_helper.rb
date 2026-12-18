ENV["RAILS_ENV"] = "test"

# PoolVersion and PostVersion connect with DATABASE_URL directly, so if it doesn't name a database they would connect
# to the development database instead of the test database.
require "uri"
database_url = URI(ENV["DATABASE_URL"].to_s)
if !database_url.host.to_s.empty? && database_url.path.to_s.empty?
  database_url.path = "/danbooru_test"
  ENV["DATABASE_URL"] = database_url.to_s
end

# Enable coverage only when COVERAGE is set or when running the whole test suite with `bin/rails test`, not when running individual test files.
if !ENV["COVERAGE"].to_s.empty?
  require "simplecov"
  require "simplecov-cobertura"

  # Silence `coverage data provided by Coverage exceeds number of lines` warnings in .erb files, which occur because ERB
  # eval coverage can include synthetic wrapper lines that exceed source line count.
  module SimpleCov
    module SourceFileErbWarningPatch
      def coverage_exceeding_source_warn
        super unless filename.end_with?(".erb")
      end
    end
  end

  SimpleCov::SourceFile.prepend(SimpleCov::SourceFileErbWarningPatch)

  SimpleCov.start "rails" do
    group "Extractors", "app/logical/source"
    group "Libraries", ["app/logical", "lib"]
    group "Components", "app/components"
    group "Policies", "app/policies"
    group "Views", "app/views"

    enable_coverage :branch
    enable_coverage :eval

    formatter SimpleCov::Formatter::MultiFormatter.new([
      SimpleCov::Formatter::HTMLFormatter,      # tmp/coverage/index.html
      SimpleCov::Formatter::CoberturaFormatter, # tmp/coverage/coverage.xml (used by codecov in .github/workflows/test.yaml)
    ])

    coverage_dir "tmp/coverage"
  end
end

require_relative "../config/environment"
require "faker"
require "rails/test_help"

# Make Shakapacker only compile the packs once, on the first pack lookup. Otherwise Shakapacker hashes every watched
# file on every lookup, which is slow.
Shakapacker.compiler.singleton_class.prepend(Module.new do
  def compile
    @compile ||= super
  end
end)

# Use the cheapest bcrypt cost so that creating users in tests is fast.
BCrypt::Engine.cost = BCrypt::Engine::MIN_COST

Rails.root.glob("test/factories/*.rb").each { |file| require file }
Rails.root.glob("test/test_helpers/*.rb").each { |file| require file }

# Escape HTML in test names. Remove this once minitest-reporters does it: https://github.com/minitest-reporters/minitest-reporters/pull/377
html_reporter = Minitest::Reporters::HtmlReporter.new(reports_dir: "tmp/html-test-results")
def html_reporter.friendly_name(test) = ERB::Util.h(super)

Minitest::Reporters.use!([
  Minitest::Reporters::ProgressReporter.new(detailed_skip: false),
  html_reporter,
  Minitest::Reporters::JUnitReporter.new("tmp/junit-test-results"),
  (GithubReporter.new(summary_path: ENV["GITHUB_STEP_SUMMARY"]) if ENV["GITHUB_STEP_SUMMARY"].present?),
].compact)

Minitest::Test.prepend(GithubReporter::Metadata) if ENV["GITHUB_STEP_SUMMARY"].present?

# Print the test name and every thread's backtrace when a test takes too long, so a hung test run shows which test hung.
Minitest::Test.prepend(Module.new do
  def run
    watchdog = Thread.new do
      sleep 2.minutes
      backtraces = Thread.list.map { |thread| "#{thread.inspect}\n  #{thread.backtrace&.join("\n  ")}" }
      warn "\n#{self.class}##{name} has been running for over 2 minutes (pid #{Process.pid}):\n\n#{backtraces.join("\n\n")}\n"
    end

    super
  ensure
    watchdog&.kill
  end
end)

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :minitest
    with.library :rails
  end
end

Rails.application.load_seed

class ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include FactoryBot::Syntax::Methods
  extend PostArchiveTestHelper
  extend PoolArchiveTestHelper
  include AutotaggerHelper
  include BulkUpdateRequestTestHelper
  include DatabaseTestHelper
  include IqdbTestHelper
  include MediaFileTestHelper
  include ReportbooruHelper
  include UploadTestHelper
  include UrlTestHelper
  include VcrHelper
  extend NormalizeAttributeHelper

  mock_post_version_service!
  mock_pool_version_service!

  unless Danbooru.config.debug_mode.to_s.truthy?
    parallelize
    parallelize_setup do |worker|
      Rails.application.load_seed

      ENV["DANBOORU_TEST_WORKER"] = worker.to_s

      if defined?(SimpleCov)
        SimpleCov.command_name "#{SimpleCov.command_name}-#{worker}"
      end
    end
  end

  parallelize_teardown do
    if defined?(SimpleCov)
      SimpleCov.result
    end
  end

  setup do
    Socket.stubs(:gethostname).returns("www.example.com")

    # Give each test its own temp dir, so tests can't see temp files left by other tests.
    @old_tmpdir = ENV.fetch("TMPDIR", nil)
    @test_tmpdir = Dir.mktmpdir("danbooru-test-")
    ENV["TMPDIR"] = @test_tmpdir

    @temp_dir = Dir.mktmpdir("danbooru-uploads-")
    storage_manager = StorageManager::Local.new(base_url: "https://www.example.com/data", base_dir: @temp_dir)
    Danbooru.config.stubs(:storage_manager).returns(storage_manager)
    Danbooru.config.stubs(:backup_storage_manager).returns(StorageManager::Null.new)
    Danbooru.config.stubs(:rate_limits_enabled?).returns(false)
    Danbooru.config.stubs(:autotagger_url).returns(nil)
    Danbooru.config.stubs(:iqdb_url).returns(nil)
    Danbooru.config.stubs(:captcha_site_key).returns(nil)

    at_exit { FileUtils.rm_rf(@test_tmpdir) }
  end

  teardown do
    ENV["TMPDIR"] = @old_tmpdir
    FileUtils.rm_rf(@test_tmpdir)
    Cache.clear
  end

  # Wait for a forked process to exit. A fork of a multithreaded process can hang, so kill it and fail the test instead
  # of hanging the whole test run.
  #
  # @rbs return: Process::Status -- The exit status of the process.
  def wait_for_fork(pid, timeout: 10.seconds)
    Timeout.timeout(timeout) { Process.wait2(pid).last }
  rescue Timeout::Error
    Process.kill(:KILL, pid)
    Process.wait(pid)
    flunk("forked process #{pid} didn't exit after #{timeout.inspect}")
  end

  def as(user, &block)
    CurrentUser.scoped(user, &block)
  end

  def assert_search_equals(expected_results, current_user: User.anonymous, **params)
    klass = subject.is_a?(ApplicationRecord) ? subject.class : subject
    results = klass.search(params, current_user)

    assert_equal(Array(expected_results).map(&:id), results.ids)
  end
end

class ActionDispatch::IntegrationTest
  extend ControllerHelper

  register_encoder :xml, response_parser: ->(body) { Nokogiri.XML(body) }
  register_encoder :atom, response_parser: ->(body) { Nokogiri.XML(body) }
  register_encoder :html, response_parser: ->(body) { Nokogiri.HTML5(body) }

  # Log in as the user. If `reauthenticate` is true, also confirm their password (and 2FA code) so they can access
  # pages that use `requires_reauthentication`.
  def login_as(user, reauthenticate: false)
    return if user.nil? || user.is_anonymous?
    current_user_id = request&.session&.dig(:user_id)

    # 2FA codes can only be used once, so forget each code used here, so the test can still use the current code.
    if current_user_id != user.id
      delete session_path if current_user_id.present? # logout
      post session_path, params: { session: { name: user.name, password: user.password }}

      if user.totp.present?
        post verify_totp_session_path, params: { totp: { user_id: user.signed_id(purpose: "verify_totp/#{session[:session_id]}"), code: user.totp.code }}
        User.find(user.id).update!(totp_last_used_at: nil)
      end
    end

    if reauthenticate
      post reauthenticate_session_path, params: { session: { password: user.password, verification_code: user.totp&.code }}
      User.find(user.id).update!(totp_last_used_at: nil) if user.totp.present?
    end
  end

  def method_authenticated(method_name, url, user, reauthenticate: false, **options)
    login_as(user, reauthenticate:)
    send(method_name, url, **options)
  end

  def get_auth(url, user, **options)
    method_authenticated(:get, url, user, **options)
  end

  def post_auth(url, user, **options)
    method_authenticated(:post, url, user, **options)
  end

  def put_auth(url, user, **options)
    method_authenticated(:put, url, user, **options)
  end

  def delete_auth(url, user, **options)
    method_authenticated(:delete, url, user, **options)
  end

  # Assert that a .js response consists of a single notice with the given DText message.
  #
  # @example
  #   assert_js_notice(:error, "[[foo]] must have a wiki page")
  #   # Matches: Danbooru.Notice.error("<a ... href=\"/wiki_pages/foo\" ...>foo<\/a> must have a wiki page");
  #
  # @rbs type: Symbol -- The type of notice (`:error` or `:info`).
  # @rbs dtext: String -- The expected notice message, as DText.
  def assert_js_notice(type, dtext)
    match = response.body.strip.match(/\ADanbooru\.Notice\.(error|info)\("(.*)"\);\z/m)
    assert_not_nil(match, "Expected a Danbooru.Notice call, got: #{response.body}")

    # Undo `escape_javascript`, which turns newlines into `\n` and puts a backslash in front of `\ " ' ` $` and `</`.
    message = match[2].gsub(/\\(.)/m) { ($1 == "n") ? "\n" : $1 }
    assert_equal([type.to_s, DText.new(dtext, inline: true).format_text], [match[1], message])
  end
end

module Source::Tests; end

class ActiveSupport::ExtractorTestCase < ActiveSupport::TestCase
  include ExtractorTestHelper

  self.use_vcr = false

  setup do
    skip "Skipping extractor tests as configured by the environment." if ENV["DANBOORU_SKIP_EXTRACTOR_TESTS"].to_s.truthy?
  end
end
