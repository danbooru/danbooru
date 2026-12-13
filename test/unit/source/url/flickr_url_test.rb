require "test_helper"

module Source::Tests::URL
  class FlickrUrlTest < ActiveSupport::TestCase
    context "Flickr URLs" do
      should be_page_url(
        "https://www.flickr.com/photos/shirasaki408/49398982266/",
      )

      should be_profile_url(
        "https://www.flickr.com/people/shirasaki408/",
        "https://www.flickr.com/photos/shirasaki408/",
        "https://www.flickr.com/photos/hizna/sets/72157629448846789/",
      )
    end

    should parse_url("https://www.flickr.com/people/shirasaki408/").into(site_name: "Flickr")
    should parse_url("https://www.flickr.com/photos/shirasaki408/49398982266/").into(username: "shirasaki408", photo_id: "49398982266", page_url: "https://www.flickr.com/photos/shirasaki408/49398982266", profile_url: "https://www.flickr.com/people/shirasaki408", bad_source?: false)

    should parse_url("https://www.flickr.com/photos/tags/cat").into(username: nil, profile_url: nil)
    should parse_url("https://www.flickr.com/photos/upload").into(username: nil, profile_url: nil)
    should parse_url("https://www.flickr.com/photos/organize").into(username: nil, profile_url: nil)
    should_not parse_url("https://www.flickr.com/photos/Organize/123").into(username: "Organize")
    should parse_url("https://www.flickr.com/photos/a%3Fb/123").into(page_url: nil)
  end
end
