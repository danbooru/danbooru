require "test_helper"

module Source::Tests::URL
  class PostypeUrlTest < ActiveSupport::TestCase
    context "Postype URLs" do
      should be_image_url(
        "https://d3mcojo3jv0dbr.cloudfront.net/2021/03/19/20/57/7e8c74bfe4a77f6a037ed8b02194955c.webp?w=240&h=180&q=65",
        "https://d2ufj6gm1gtdrc.cloudfront.net/2018/09/10/22/49/e91aea7d82404cdfcb12ecbc99ef856f.jpg",
        "https://i.postype.com/2017/01/27/01/28/22c423dd569a1c2aaec66bc551c54d5b.png?w=1000",
        "https://c3.postype.com/2017/07/04/21/29/42fc32581770dd593788cce89652f757.png",
        "https://www.postype.com/_next/image?url=https%3A%2F%2Fd3mcojo3jv0dbr.cloudfront.net%2F2024%2F04%2F03%2F12%2F46%2F1ffb36f1881b16a5c5881fc6eaa06179.jpeg%3Fw%3D1000%26h%3D700%26q%3D65&w=3840&q=75",
      )

      should be_page_url(
        "https://luland.postype.com/post/11659399",
        "https://www.postype.com/@fruitsnoir/post/5316533",
        "https://www.postype.com/en/@sanoonsnowfield/post/21587023",
      )

      should be_profile_url(
        "https://luland.postype.com",
        "https://luland.postype.com/posts",
        "https://www.postype.com/profile/@ep58bc",
        "https://www.postype.com/profile/@ep58bc/posts",
        "https://www.postype.com/@fruitsnoir",
        "https://www.postype.com/@fruitsnoir/post",
      )

      should be_bad_source(
        "https://posty.pe/343rpc",
      )

      should parse_url("https://nanbongman0.postype.com/series/964724/타투리소스").into(blogname: "nanbongman0", series_id: "964724", page_url: nil)
      should parse_url("https://www.postype.com/@fruitsnoir/series/450088").into(series_id: "450088", profile_url: "https://www.postype.com/@fruitsnoir", page_url: nil)
      should parse_url("https://d33pksfia2a94m.cloudfront.net/assets/img/brand/favicon.png").into(image_url?: true, full_image_url: nil)
      should parse_url("https://posty.pe/343rpc").into(redirect_id: "343rpc", extractor_class: Source::Extractor::URLShortener)
      should parse_url("https://www.postype.com/@fruitsnoir/post/5776600").into(extractor_class: Source::Extractor::Postype)
      should parse_url("https://www.postype.com/post/12206917").into(profile_url: nil)
    end

    should parse_url("https://d3mcojo3jv0dbr.cloudfront.net/2021/03/19/20/57/7e8c74bfe4a77f6a037ed8b02194955c.webp?w=240&h=180&q=65").into(site_name: "Postype")

    should parse_url("https://www.postype.com/en/@sanoonsnowfield/post/21587023").into(blogname: "sanoonsnowfield", post_id: "21587023")

    should parse_url("https://luland.postype.com/post/11659399").into(blogname: "luland", post_id: "11659399")
    should parse_url("https://www.postype.com/post/12206917").into(blogname: nil, post_id: "12206917")
    should parse_url("https://luland.postype.com/post/abc").into(page_url: nil)
    should parse_url("https://nanbongman0.postype.com/series/abc").into(series_id: nil)

    should parse_url("https://postype.com/@fruitsnoir/post/5316533").into(blogname: "fruitsnoir", post_id: "5316533", page_url: "https://www.postype.com/@fruitsnoir/post/5316533")
    should parse_url("https://postype.com/@fruitsnoir").into(blogname: "fruitsnoir", profile_url: "https://www.postype.com/@fruitsnoir")
    should parse_url("https://postype.com/profile/@ep58bc").into(username: "ep58bc", profile_url: "https://www.postype.com/profile/@ep58bc")
    should parse_url("https://www.postype.com/_next/image?url=https%3A%2F%2Fi.pximg.net%2Fimg-original%2Fimg%2F2014%2F10%2F03%2F18%2F10%2F20%2F46324488_p0.png&w=3840&q=75").into(full_image_url: nil)
  end
end
