require "test_helper"

module Source::Tests::URL
  class DanbooruUrlTest < ActiveSupport::TestCase
    context "Danbooru URLs" do
      should be_image_url(
        "https://cdn.donmai.us/sample/8d/81/__sonetto_reverse_1999_drawn_by_beishang_yutou__sample-8d819da4871c3ca39f428999df8220ce.jpg",
        "https://cdn.donmai.us/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg",
        "https://cdn.donmai.us/8d/81/8d819da4871c3ca39f428999df8220ce.jpg",
        "https://danbooru.donmai.us/data/8d/81/8d819da4871c3ca39f428999df8220ce.jpg",
        "https://cdn.donmai.us/8d819da4871c3ca39f428999df8220ce.jpg",
      )

      should be_page_url(
        "https://danbooru.donmai.us/posts/1",
        "https://danbooru.donmai.us/posts/1.json",
        "https://danbooru.donmai.us/posts?md5=8d819da4871c3ca39f428999df8220ce",
        "https://danbooru.donmai.us/media_assets/1",
      )

      should be_profile_url(
        "https://danbooru.donmai.us/users/1",
        "https://danbooru.donmai.us/users/1.json",
      )

      should parse_url("https://cdn.donmai.us/sample/8d/81/sample-8d819da4871c3ca39f428999df8220ce.jpg").into(candidate_full_image_urls: %w[jpg png gif mp4 webm webp avif zip swf].map { |ext| "https://cdn.donmai.us/original/8d/81/8d819da4871c3ca39f428999df8220ce.#{ext}" })
    end

    should parse_url("https://cdn.donmai.us/sample/8d/81/__sonetto_reverse_1999_drawn_by_beishang_yutou__sample-8d819da4871c3ca39f428999df8220ce.jpg").into(site_name: "Danbooru")
    should parse_url("https://cdn.donmai.us/8d819da4871c3ca39f428999df8220ce.jpg").into(md5: "8d819da4871c3ca39f428999df8220ce", full_image_url: "https://cdn.donmai.us/original/8d/81/8d819da4871c3ca39f428999df8220ce.jpg")

    should parse_url("https://danbooru.donmai.us/wiki_pages/8d819da4871c3ca39f428999df8220ce.json").into(image_url?: false, md5: nil, page_url: nil)
    should parse_url("https://danbooru.donmai.us/pools/x8d819da4871c3ca39f428999df8220ce.json").into(image_url?: false, md5: nil)
    should parse_url("https://cdn.donmai.us/original/8D/81/8D819DA4871C3CA39F428999DF8220CE.jpg").into(md5: "8d819da4871c3ca39f428999df8220ce", page_url: "https://danbooru.donmai.us/posts?md5=8d819da4871c3ca39f428999df8220ce")
    should parse_url("https://cdn.donmai.us/360x360/8d/81/8d819da4871c3ca39f428999df8220ce.webp").into(image_url?: true, md5: "8d819da4871c3ca39f428999df8220ce")
    should parse_url("https://cdn.donmai.us/ſample/8d/81/8d819da4871c3ca39f428999df8220ce.jpg").into(md5: nil)
    should parse_url("http://hijiribe.donmai.us/data/sample/sample-8d819da4871c3ca39f428999df8220ce.jpg").into(image_url?: true, md5: "8d819da4871c3ca39f428999df8220ce", page_url: "https://danbooru.donmai.us/posts?md5=8d819da4871c3ca39f428999df8220ce")
  end
end
