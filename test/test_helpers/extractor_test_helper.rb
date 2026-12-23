module ExtractorTestHelper
  extend ActiveSupport::Concern

  # A helper method to automate all the checks needed to make sure that a strategy does not break.
  #
  # * If media_files is present, then it tests that the downloaded files have the given attributes.
  # * If deleted is true, it skips the downloading check, but it still tries everything else and makes sure nothing breaks.
  # * Use `options: { fetch_unknown_sites: true }` for sites on custom domains. Otherwise we don't send requests to them.
  # * Any passed kwargs parameter is tested against the strategy.

  class_methods do
    def strategy_should_work(url, arguments = {})
      # XXX: can't use **kwargs because of a bug with shoulda-context
      call_location = caller_locations.find { |loc| loc.path.end_with?("_test.rb") }&.to_s || caller_locations(1, 1).first.to_s
      referer = arguments.delete(:referer)
      deleted = arguments.delete(:deleted)
      media_files = arguments.delete(:media_files)
      image_sources = arguments.delete(:image_sources)
      options = arguments.delete(:options).to_h

      should "work" do
        strategy = Source::Extractor.find(url, referer, **options)

        assert_nothing_raised { strategy.to_h }

        assert_equal(Array, strategy.image_urls.class, "image_urls should be an Array")
        assert_not(strategy.image_urls.include?(nil), "image_urls should not contain nil")
        assert(strategy.image_urls.all?(String), "image_urls should contain only strings")

        unless media_files.nil?
          # Downloads are allowed to be redirected to unknown sites, like when uploading.
          downloader = Source::Extractor.find(url, referer, **options, fetch_unknown_sites: true)
          files = strategy.image_urls.map { |image_url| downloader.download_file!(image_url) }

          assert_equal(media_files.size, files.size, "expected #{media_files.size} images; got #{files.size}")

          media_files.zip(files).each do |expected_file_attributes, actual_file|
            expected_file_attributes.each do |attribute, expected_value|
              actual_value = actual_file.send(attribute)

              if expected_value.nil?
                assert_nil(actual_value, "expected #{attribute} to be nil; got #{actual_value}")
              else
                assert_equal(expected_value, actual_value, "expected #{attribute} to be #{expected_value}; got #{actual_value}")
              end
            end
          end
        end

        if image_sources.present?
          assert_equal(image_sources.size, strategy.image_sources.size, "expected #{image_sources.size} image sources; got #{strategy.image_sources.size}")

          image_sources.zip(strategy.image_sources).each do |expected_child_attributes, actual_child_source|
            should_match_source_data(actual_child_source, expected_child_attributes)
          end
        end

        if arguments.include?(:profile_url)
          profile_url = arguments.delete(:profile_url)
          should_handle_artists_correctly(strategy, profile_url)
        end

        if arguments.include?(:tags)
          tags = arguments.delete(:tags)
          should_validate_tags(strategy, tags)
        end

        if arguments.include?(:translated_tags)
          translated_tags = arguments.delete(:translated_tags)
          assert_equal(translated_tags.sort, strategy.translated_tags.map(&:name).sort)
        end

        should_match_source_data(strategy, arguments)
      rescue Minitest::Assertion => e
        raise e.exception("Defined at: #{call_location}\n#{e.message}")
      end
    end
  end

  def should_handle_artists_correctly(strategy, profile_url)
    if profile_url.nil?
      assert_nil(strategy.profile_url)
    else
      artist = create(:artist, name: strategy.tag_name || SecureRandom.uuid, url_string: profile_url)
      assert_equal(profile_url, strategy.profile_url)
      assert_equal([artist], strategy.artists.to_a, "should find the artist with the same profile url")
    end
  end

  def should_validate_tags(strategy, expected_tags = nil)
    actual_tags = strategy.tags
    assert_equal(Array, actual_tags.class, "tags should be an Array")
    assert(actual_tags.all?(Array), "tags should be an Array of Arrays")

    if expected_tags.blank?
      assert_equal([], actual_tags, "tags should be empty")
    elsif expected_tags.first.instance_of?(Array)
      assert_equal(expected_tags.sort, actual_tags.sort, "Tags expected but not found: #{expected_tags.difference(actual_tags)}. Tags found but not expected: #{actual_tags.difference(expected_tags)}")
    elsif expected_tags.first.instance_of?(String)
      expected = expected_tags.map(&:downcase).sort
      actual = actual_tags.map { it.first.downcase }.sort
      assert_equal(expected, actual, "Tags expected but not found: #{expected.difference(actual)}. Tags found but not expected: #{actual.difference(expected)}")
    end
  end

  def should_match_source_data(strategy, methods_to_test)
    # check any method that is passed as kwargs, in order to hardcode as few things as possible
    # XXX can't use **kwargs because of a bug with shoulda-context, so we're using a hash temporarily
    methods_to_test.each do |method_name, expected_value|
      actual_value = strategy.public_send(method_name)

      if expected_value.is_a?(Regexp)
        assert_match(expected_value, actual_value, "#{method_name}: #{expected_value} should match #{actual_value}")
      elsif expected_value.is_a?(Array) && expected_value.grep(Regexp).any?
        expected_value.zip(actual_value).each do |expected, actual|
          assert_match(expected, actual)
        end
      elsif expected_value.is_a?(Array)
        assert_equal(expected_value.sort, actual_value.sort, "#{method_name}: #{expected_value} should match #{actual_value}")
      elsif expected_value.nil?
        assert_nil(actual_value, "#{method_name}: #{actual_value} should be nil")
      else
        assert_equal(expected_value, actual_value, "#{method_name}: #{expected_value} should match #{actual_value}")
      end
    end
  end
end
