require "test_helper"

class DanbooruDefaultConfigTest < ActiveSupport::TestCase
  context "Settings from environment variables" do
    setup do
      @env = ENV.to_h.slice("DANBOORU_CANONICAL_URL")
      ENV.delete("DANBOORU_CANONICAL_URL")
    end

    teardown do
      ENV.delete("DANBOORU_CANONICAL_URL")
      ENV.update(@env)
    end

    should "fall back to the config file when they're blank" do
      default_url = Danbooru.config.canonical_url

      ENV["DANBOORU_CANONICAL_URL"] = "https://booru.example.com"
      assert_equal("https://booru.example.com", Danbooru.config.canonical_url)

      ENV["DANBOORU_CANONICAL_URL"] = ""
      assert_equal(default_url, Danbooru.config.canonical_url)
    end
  end

  context "Danbooru.config.log_level" do
    setup do
      @env = ENV.to_h.slice("RAILS_LOG_LEVEL", "DANBOORU_DEBUG_MODE")
      ENV.delete("RAILS_LOG_LEVEL")
    end

    teardown do
      ENV.delete("DANBOORU_DEBUG_MODE")
      ENV.update(@env)
    end

    should "be debug when DANBOORU_DEBUG_MODE is true" do
      ENV["DANBOORU_DEBUG_MODE"] = "true"
      assert_equal(:debug, Danbooru.config.log_level)
    end

    should "not be debug when DANBOORU_DEBUG_MODE is false" do
      ENV["DANBOORU_DEBUG_MODE"] = "false"
      assert_equal(:fatal, Danbooru.config.log_level)
    end
  end
end
