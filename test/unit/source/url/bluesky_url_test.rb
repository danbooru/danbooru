require "test_helper"

module Source::Tests::URL
  class BlueskyUrlTest < ActiveSupport::TestCase
    context "Bluesky URLs" do
      should be_image_url(
        "https://cdn.bsky.app/img/feed_fullsize/plain/did:plc:3jogsxcisdcdzwjobhxbav2w/bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4@jpeg",
        "https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4",
        "https://morel.us-east.host.bsky.network/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4",
      )

      should be_page_url(
        "https://bsky.app/profile/ixy.bsky.social/post/3kkvo4d4jd32g",
        "https://bsky.app/profile/did:plc:3jogsxcisdcdzwjobhxbav2w/post/3kkvo4d4jd32g",
      )

      should be_profile_url(
        "https://bsky.app/profile/ixy.bsky.social",
        "https://bsky.app/profile/did:plc:3jogsxcisdcdzwjobhxbav2w",
        "https://ixy.bsky.social",
      )

      should be_secondary_url(
        "https://bsky.app/profile/did:plc:3jogsxcisdcdzwjobhxbav2w",
      )

      should_not be_secondary_url(
        "https://bsky.app/profile/ixy.bsky.social",
        "https://ixy.bsky.social",
      )

      should parse_url("https://cdn.bsky.app/img/feed_fullsize/plain/did:plc:3jogsxcisdcdzwjobhxbav2w/bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4").into(
        full_image_url: "https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:3jogsxcisdcdzwjobhxbav2w&cid=bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4",
      )
    end

    should parse_url("https://cdn.bsky.app/img/feed_fullsize/plain/did:plc:3jogsxcisdcdzwjobhxbav2w/bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4@jpeg").into(site_name: "Bluesky")

    should parse_url("https://bsky.social/xrpc/com.atproto.sync.getBlob?did=did:plc:abc%26cid%3Devil%23&cid=bafk").into(full_image_url: nil, profile_url: nil)
    should parse_url("https://cdn.bsky.app/img/feed_fullsize/plain/notadid/bafkreiawa4vn5k37h2mlpwuhaqmeog3hsfe3z47iot7reqxjlff6juyge4@jpeg").into(profile_url: nil)
    should parse_url("https://bsky.app/profile/ixy.bsky.social").into(full_image_url: nil)
    should parse_url("https://bsky.social").into(user_handle: nil, profile_url: nil)
    should parse_url("https://www.bsky.social").into(user_handle: nil, profile_url: nil)

    should parse_url("https://cdn.bsky.app/img/feed_fullsize/plain/did:plc:3jogsxcisdcdzwjobhxbav2w/a%3Fb%26c@jpeg").into(full_image_url: nil)
  end
end
