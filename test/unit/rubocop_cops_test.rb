require "test_helper"
require "rubocop"
Rails.root.glob("lib/rubocop/cop/danbooru/*.rb").each { |file| require file.to_s }

# Tests for the custom cops in lib/rubocop/cop/danbooru.
class RubocopCopsTest < ActiveSupport::TestCase
  def offenses(cop_class, source)
    processed_source = RuboCop::ProcessedSource.new(source, RUBY_VERSION.to_f)
    offenses = RuboCop::Cop::Commissioner.new([cop_class.new]).investigate(processed_source).offenses
    offenses.map { |offense| offense.message.delete_prefix("#{cop_class.cop_name}: ") }
  end

  context "The Danbooru/ExtractorHelpers cop" do
    setup do
      @cop = RuboCop::Cop::Danbooru::ExtractorHelpers
    end

    should "flag JSON.parse" do
      assert_equal([@cop::JSON_MSG], offenses(@cop, "JSON.parse(text)"))
      assert_equal([@cop::JSON_MSG], offenses(@cop, "::JSON.parse(text)"))
      assert_equal([@cop::JSON_MSG], offenses(@cop, "JSON.parse!(text)"))
      assert_equal([@cop::JSON_MSG], offenses(@cop, "JSON.load(text)"))
    end

    should "flag other URL escaping methods" do
      assert_equal([@cop::ESCAPE_MSG], offenses(@cop, "CGI.escape(tag)"))
      assert_equal([@cop::ESCAPE_MSG], offenses(@cop, "CGI.escape_uri_component(tag)"))
      assert_equal([@cop::ESCAPE_MSG], offenses(@cop, "URI.encode_www_form_component(tag)"))
      assert_equal([@cop::ESCAPE_MSG], offenses(@cop, "URI.encode_uri_component(tag)"))
      assert_equal([@cop::ESCAPE_MSG], offenses(@cop, "ERB::Util.url_encode(tag)"))
    end

    should "flag new HTTP clients" do
      assert_equal([@cop::HTTP_MSG], offenses(@cop, "Danbooru::Http.external"))
      assert_equal([@cop::HTTP_MSG], offenses(@cop, "::Danbooru::Http.new.get(url)"))
    end

    should "not flag the helpers or unrelated calls" do
      assert_equal([], offenses(@cop, "text.parse_json"))
      assert_equal([], offenses(@cop, "Danbooru::URL.escape(tag)"))
      assert_equal([], offenses(@cop, "CGI.escapeHTML(text)"))
      assert_equal([], offenses(@cop, "http.cache(1.minute).parsed_get(url)"))
      assert_equal([], offenses(@cop, "begin; rescue Danbooru::Http::DownloadError; end"))
    end

    # Run the real bin/rubocop from a subdirectory, so this also checks that the plugin and its Include and
    # Exclude paths don't depend on the current directory.
    should "only run on extractors with the repo's .rubocop.yml" do
      assert_equal([@cop::JSON_MSG], rubocop_offenses("extractor/zerochan.rb", "JSON.parse(text)"))
      assert_equal([@cop::JSON_MSG], rubocop_offenses("url/zerochan.rb", "JSON.parse(text)"))
      assert_equal([], rubocop_offenses("extractor.rb", "JSON.parse(text)"))
      assert_equal([], rubocop_offenses("../../models/post.rb", "JSON.parse(text)"))
    end
  end

  context "The Danbooru/SafeNavigationOperatorCall cop" do
    setup do
      @cop = RuboCop::Cop::Danbooru::SafeNavigationOperatorCall
    end

    should "flag operator methods called with &." do
      assert_equal(["Don't call `[]` with `&.`. Call a named method like `dig` or `attr` instead, or check for nil first."], offenses(@cop, "element&.[](:class)"))
      assert_equal(["Don't call `[]=` with `&.`. Call a named method like `dig` or `attr` instead, or check for nil first."], offenses(@cop, "hash&.[]=(:key, 1)"))
      assert_equal(["Don't call `+` with `&.`. Call a named method like `dig` or `attr` instead, or check for nil first."], offenses(@cop, "x&.+(1)"))
      assert_equal(2, offenses(@cop, "a&.[](:b)&.[](:c)").size)
    end

    should "not flag named methods or operators called without &." do
      assert_equal([], offenses(@cop, "element&.attr(:class)"))
      assert_equal([], offenses(@cop, "hash&.dig(:key)"))
      assert_equal([], offenses(@cop, "hash[:key]"))
      assert_equal([], offenses(@cop, "x + 1"))
    end
  end

  def rubocop_offenses(path, source)
    args = [Rails.root.join("bin/rubocop").to_s, "--only", "Danbooru/ExtractorHelpers", "--format", "json", "--stdin", path]
    output, _status = Open3.capture2(*args, stdin_data: source, chdir: Rails.root.join("app/logical/source"))
    JSON.parse(output)["files"].flat_map { |file| file["offenses"] }.map { |offense| offense["message"].delete_prefix("Danbooru/ExtractorHelpers: ") }
  end
end
