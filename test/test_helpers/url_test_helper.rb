# frozen_string_literal: true

# A custom Shoulda matcher for testing Source::URL.parse behavior.
#
# Usage:
#
#   should parse_url("https://www.pixiv.net/artworks/46324488").as(:page_url?)
#   should parse_url("https://www.pixiv.net/artworks/46324488").into(illust_id: "46324488")
#
#   should be_page_url("https://www.pixiv.net/artworks/46324488") # shorthand for `should parse_url(...).as(:page_url?)`
#   should be_image_url("https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png")
#   should be_image_sample("https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg")
#   should be_profile_url("https://www.pixiv.net/en/users/9202877")
#   should_not be_image_sample("https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png")
#
# The above are equivalent to:
#
#   should "parse https://www.pixiv.net/artworks/46324488 into page_url? = true" do
#     assert_equal(true, Source::URL.parse("https://www.pixiv.net/artworks/46324488").page_url?)
#   end
#
#   should "parse https://www.pixiv.net/artworks/46324488 into illust_id = 46324488" do
#     assert_equal("46324488", Source::URL.parse("https://www.pixiv.net/artworks/46324488").illust_id)
#   end

module UrlTestHelper
  extend ActiveSupport::Concern

  class_methods do
    # @rbs *urls: String -- The URL(s) to test.
    # @rbs return: ParseUrlMatcher -- A matcher that is used with `should` to test that the given URL(s) have the
    #   expected attributes.
    def parse_url(*urls)
      subject { urls }

      callsite = caller_locations.find { it.path.end_with?("_test.rb") } || caller_locations.find { it.path != __FILE__ && Rails.backtrace_cleaner.clean_frame(it) }
      source_location = "#{callsite.path}:#{callsite.lineno}"
      ParseUrlMatcher.new(urls, source_location:)
    end

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are image URLs.
    def be_image_url(*urls) = parse_url(*urls).as(:image_url?)

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are page URLs.
    def be_page_url(*urls) = parse_url(*urls).as(:page_url?)

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are profile URLs.
    def be_profile_url(*urls) = parse_url(*urls).as(:profile_url?)

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are image sample URLs.
    def be_image_sample(*urls) = parse_url(*urls).as(:image_sample?)

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are bad source URLs.
    def be_bad_source(*urls) = parse_url(*urls).as(:bad_source?)

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are bad links.
    def be_bad_link(*urls) = parse_url(*urls).as(:bad_link?)

    # @rbs return: ParseUrlMatcher -- A matcher that asserts that all the given URLs are secondary profile URLs.
    def be_secondary_url(*urls) = parse_url(*urls).as(:secondary_url?)
  end

  class ParseUrlMatcher
    attr_reader :urls, :parsed_urls, :expected_attributes, :errors, :source_location

    # @rbs urls: Array[String] -- The URL(s) under test.
    # @rbs source_location: String? -- The file name and line number of the test.
    def initialize(urls, source_location: nil)
      @urls = urls
      @source_location = source_location
      @parsed_urls = urls.map { |url| Source::URL.parse(url) }
      @expected_attributes = {}
      @errors = []
    end

    # @rbs predicate: Symbol -- The name of a method on the URL that is expected to return true (e.g. `:image_url?`,
    #   `:profile_url?`, etc)
    # @rbs return: ParseUrlMatcher -- A matcher that asserts that the predicate returns true for the tested URLs.
    def as(predicate)
      into(predicate => true)
    end

    # @rbs expected_attributes: Hash[Symbol, untyped] -- The attributes the parsed URL(s) are expected to have.
    # @rbs return: ParseUrlMatcher -- A matcher that asserts that the tested URLs have the expected attributes.
    def into(expected_attributes)
      @expected_attributes = expected_attributes.deep_merge(expected_attributes)
      self
    end

    # Called by Shoulda to perform the test.
    # @param _subject [Class] The value of the `subject` block.
    # @rbs return: bool -- Whether the test passed.
    def matches?(_subject)
      urls.zip(parsed_urls).each do |url, parsed_url|
        if parsed_url.nil?
          @errors << "`#{url}` to parse at #{source_location}"
          next
        end

        expected_attributes.each do |attribute, expected_value|
          actual_value = parsed_url.public_send(attribute)
          next if actual_value == expected_value

          @errors << "`Source::URL.parse('#{parsed_url}').#{attribute}` to be `#{expected_value.inspect}` not `#{actual_value.inspect}` at #{source_location}"
        end
      end

      @errors.blank?
    end

    # Called by Shoulda to perform the test in a `should_not` call. Fails if any of the URLs has any of the expected
    # attributes, so that `should_not be_image_sample(a, b)` means neither `a` nor `b` is a sample. Negated booleans must
    # be the opposite boolean, not nil, since nil means "don't know". Test nil with `into(image_sample?: nil)` instead.
    # @param _subject [Class] The value of the `subject` block.
    # @rbs return: bool -- Whether the test passed.
    def does_not_match?(_subject)
      urls.zip(parsed_urls).each do |url, parsed_url|
        if parsed_url.nil?
          @errors << "`#{url}` to fail to parse at #{source_location}"
          next
        end

        expected_attributes.each do |attribute, expected_value|
          actual_value = parsed_url.public_send(attribute)
          next if expected_value.in?([true, false]) ? actual_value == !expected_value : actual_value != expected_value

          @errors << "`Source::URL.parse('#{parsed_url}').#{attribute}` to be `#{actual_value.inspect}` at #{source_location}"
        end
      end

      @errors.blank?
    end

    # The class of the URLs under test.
    def described_type #: Class
      parsed_urls.map(&:class).uniq.sole
    end

    # The name of the test case. Must be unique.
    def description #: String
      description = "parse `#{urls.to_sentence}`"
      description += " into #{expected_attributes.map { |k, v| "#{k} = #{v}" }.to_sentence}" if expected_attributes.present?
      return description if description.size <= 500

      # Codecov drops all test results if any test name is over 1000 characters. The file and line keep the name unique.
      location = " (#{File.basename(source_location.to_s)})"
      description.truncate(500 - location.size) + location
    end

    # The error message if the tests fail in a `should` call.
    def failure_message #: String
      errors.map { "expected #{it}" }.join("\n")
    end

    # The error message if the tests fail in a `should_not` call.
    def failure_message_when_negated #: String
      errors.map { "didn't expect #{it}" }.join("\n")
    end
  end
end
