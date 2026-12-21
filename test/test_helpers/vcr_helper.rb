# frozen_string_literal: true

require "vcr"
require "webmock/minitest"

# Replay responses from other sites that are saved in test/vcr_cassettes, so tests don't fail when another site is slow
# or down. Requests that aren't saved go to the real site. To save a test's responses, run it with
# `VCR_RECORD=1 PARALLEL_WORKERS=1`. Responses are saved in one file per site, like
# test/vcr_cassettes/panchokworkshop.com.yml.
module VcrHelper
  extend ActiveSupport::Concern

  RECORD = ENV["VCR_RECORD"].present?

  # Loads every site's file as one cassette, and saves recorded responses back to the file for their site.
  module CassettePersister
    module_function

    def [](_name)
      interactions = Rails.root.glob("test/vcr_cassettes/*.yml").flat_map do |file|
        serializer.deserialize(file.read)["http_interactions"]
      end

      serializer.serialize({ "http_interactions" => interactions })
    end

    def []=(_name, content)
      interactions = serializer.deserialize(content)["http_interactions"]

      interactions.sort_by { it.dig("request", "uri") }.group_by { URI.parse(it.dig("request", "uri")).host }.each do |host, host_interactions|
        Rails.root.join("test/vcr_cassettes/#{host}.yml").write(serializer.serialize({ "http_interactions" => host_interactions }))
      end
    end

    def serializer
      VCR.cassette_serializers[:yaml]
    end
  end

  # @return [String, nil] The IP address of the Playwright server, which runs the browser in system tests.
  def self.browser_ip
    return nil unless defined?(ApplicationSystemTestCase)
    return @browser_ip if defined?(@browser_ip)

    @browser_ip = Resolv.getaddress(URI(ApplicationSystemTestCase::PLAYWRIGHT_SERVER_URL).host)
  rescue Resolv::ResolvError
    @browser_ip = nil
  end

  VCR.configure do |config|
    config.hook_into :webmock
    config.ignore_localhost = true
    config.cassette_persisters[:by_host] = CassettePersister
    config.default_cassette_options = {
      persist_with: :by_host,
      # Send requests that aren't saved to the real site, like image downloads. They're only saved when recording.
      record: :new_episodes,
      match_requests_on: [:method, :uri, :body],
      allow_playback_repeats: true,
    }

    # Save the browser's IP in system tests as a placeholder, and put the current one back when replaying, so requests
    # that include it, like the captcha's `remoteip` param, match on other machines.
    config.filter_sensitive_data("<BROWSER_IP>") { VcrHelper.browser_ip }

    config.before_record do |interaction|
      # Keep cookies, tracking IDs, and other headers specific to our requests out of the files. The encoding and length
      # headers are left out too, because the body has already been decompressed.
      interaction.request.headers.clear
      interaction.response.headers.slice!("Content-Type", "Location")

      # Don't save images and other files.
      interaction.ignore! unless interaction.response.headers["Content-Type"]&.first.to_s.start_with?("text/", "application/json")
    end
  end

  # VCR keeps a separate list of cassettes for each thread, so requests made by the app server's threads in system tests
  # wouldn't use the test's cassette. Use the test thread's cassettes in every thread instead.
  VCR.singleton_class.prepend(Module.new do
    private def current_context
      get_context(VCR::MainThread)
    end
  end)

  # Send media downloads straight to the real site, without going through WebMock, so that Danbooru::Http's size limits
  # work the same as they do outside of tests. WebMock reads the whole response before returning it. Downloads that the
  # test stubbed with `stub_request` still use the stub.
  Danbooru::Http.prepend(Module.new do
    def download_media(url, ...)
      request = WebMock::RequestSignature.new(:get, url.to_s)
      Thread.current[:vcr_skip_webmock] = WebMock::StubRegistry.instance.request_stubs.none? { it.request_pattern.matches?(request) }
      super
    ensure
      Thread.current[:vcr_skip_webmock] = nil
    end
  end)

  HTTP::Client.prepend(Module.new do
    def webmock_enabled?
      super && !Thread.current[:vcr_skip_webmock]
    end
  end)

  included do
    # Tests that need to talk to the real site set this to false, like extractor tests.
    class_attribute :use_vcr, default: true
  end

  # Start replaying before the test's setup callbacks run.
  def before_setup
    if use_vcr
      WebMock.enable!
      VCR.insert_cassette("responses")
    end

    super
  end

  # Stop replaying after the teardown callbacks run, even if one of them fails, so the next test can start again.
  def after_teardown
    super
  ensure
    if use_vcr && VCR.current_cassette
      VCR.current_cassette.new_recorded_interactions.clear unless RECORD
      VCR.eject_cassette
    end

    # webmock/minitest resets stubs in `teardown`, which test classes can override without calling super.
    WebMock.reset!
    WebMock.disable!
  end

  # WebMock is only enabled while a test is using VCR.
  WebMock.disable!
end
