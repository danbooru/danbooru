require "test_helper"

module Source::Tests::URL
  class SkebUrlTest < ActiveSupport::TestCase
    context "Skeb URLs" do
      should be_image_url(
        "https://skeb.imgix.net/requests/229088_2?bg=%23fff&auto=format&w=800&s=9cac8b76c0838f2df4f19ebc41c1ae0a",
        "https://skeb.imgix.net/uploads/origins/04d62c2f-e396-46f9-903a-3ca8bd69fc7c?bg=%23fff&auto=format&w=800&s=966c5d0389c3b94dc36ac970f812bef4",
        "https://si.imgix.net/17e73ecf/uploads/origins/5097b1e1-18ce-418e-82f0-e7e2cdab1cea?bg=%23fff&auto=format&txt=SAMPLE&fm=mp4&w=800&s=701f0e4a2c63865fe7e295b6c66b543b",
        "https://si.imgix.net/a5dd8523/requests/191942_0?bg=%23fff&auto=format&txt=SAMPLE&fm=webp&w=800&s=80e19a49375f63973ffe3674553a230c",
        "https://skeb-production.s3.ap-northeast-1.amazonaws.com/uploads/outputs/20f9d68f-50ec-44ae-8630-173fc38a2d6a?response-content-disposition=attachment%3B%20filename%3D%22458093-1.output.mp4%22%3B%20filename%2A%3DUTF-8%27%27458093-1.output.mp4&response-content-type=video%2Fmp4&X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIAIVPUTFQBBL7UDSUA%2F20220221%2Fap-northeast-1%2Fs3%2Faws4_request&X-Amz-Date=20220221T200057Z&X-Amz-Expires=604800&X-Amz-SignedHeaders=host&X-Amz-Signature=7f028cfd9a56344cf1d42410063fad3ef30a1e47b83cef047247e0c37df01df0",
        "https://fcdn.skeb.jp/uploads/outputs/734e0c33-878c-4a83-bbf8-6212be31abbe?response-content-disposition=inline&Expires=1676373664&Signature=MpNqM4OiJIdkdG0o7q~22bmEA39FFhi4XXRQp5jb3RC0JxH5w6uDd6vJ552v08JGafajn-BaHYnMBg3kH86xUM8w5ySzqYB9fqHbdeIu2iiTtttQif6IdQEJnBPYrH56KXsFMftkf1nn18~GX~HSount0wnYPfPZ7bts7AepbeqOmPEspfnFMkJfemVWGCFKK-cIW1jfi2ZiAEOeSSBqxGDBJhD0LP9eJEZMJkk3ZTeFMJcTFHFXfa35wEzaZP7c6pFNKeIC8SVa2zqER46HrGPsAW316kVgfzFCP9vQ~XgZevjGJRC9BBhHLpuOKEZR-QG1ucQvPQg38cVP5DhwcQ__&Key-Pair-Id=K1GS3H53SEO647",
        "https://cdn.skeb.jp/uploads/outputs/734e0c33-878c-4a83-bbf8-6212be31abbe?response-content-disposition=inline&Expires=1676373664&Signature=MpNqM4OiJIdkdG0o7q~22bmEA39FFhi4XXRQp5jb3RC0JxH5w6uDd6vJ552v08JGafajn-BaHYnMBg3kH86xUM8w5ySzqYB9fqHbdeIu2iiTtttQif6IdQEJnBPYrH56KXsFMftkf1nn18~GX~HSount0wnYPfPZ7bts7AepbeqOmPEspfnFMkJfemVWGCFKK-cIW1jfi2ZiAEOeSSBqxGDBJhD0LP9eJEZMJkk3ZTeFMJcTFHFXfa35wEzaZP7c6pFNKeIC8SVa2zqER46HrGPsAW316kVgfzFCP9vQ~XgZevjGJRC9BBhHLpuOKEZR-QG1ucQvPQg38cVP5DhwcQ__&Key-Pair-Id=K1GS3H53SEO647",
      )

      should be_page_url(
        "https://skeb.jp/@OrvMZ/works/3",
        "https://skeb.jp/works/133404",
      )

      should be_profile_url(
        "https://skeb.jp/@asanagi",
        "https://www.skeb.jp/@asanagi",
        "https://skeb.jp/asanagi",
      )

      should parse_url("https://skeb.jp/@OrvMZ/works/3").into(
        page_url: "https://skeb.jp/@OrvMZ/works/3",
        api_url: "https://skeb.jp/api/users/OrvMZ/works/3",
        profile_url: "https://skeb.jp/@OrvMZ",
      )

      should parse_url("https://skeb.jp/works/133404").into(
        page_url: "https://skeb.jp/works/133404",
        api_url: "https://skeb.jp/api/works/133404",
      )

      should parse_url("https://si.imgix.net/17e73ecf/uploads/origins/5097b1e1-18ce-418e-82f0-e7e2cdab1cea?bg=%23fff&auto=format&txt=SAMPLE&fm=mp4&w=800&s=701f0e4a2c63865fe7e295b6c66b543b").into(
        animated?: true,
        watermarked?: true,
      )

      should parse_url("https://si.imgix.net/a5dd8523/requests/191942_0?bg=%23fff&auto=format&fm=webp&w=800&s=80e19a49375f63973ffe3674553a230c").into(
        animated?: false,
        watermarked?: false,
      )

      should parse_url("https://skeb.jp/@OrvMZ/works/3").into(api_url: "https://skeb.jp/api/users/OrvMZ/works/3")
      should parse_url("https://skeb.jp/@OrvMZ").into(api_url: nil)
    end

    should parse_url("https://skeb.imgix.net/requests/229088_2?bg=%23fff&auto=format&w=800&s=9cac8b76c0838f2df4f19ebc41c1ae0a").into(site_name: "Skeb")
    should_not parse_url("https://foo.imgix.net/requests/199886_0").into(site_name: "Skeb")

    context "Malformed URLs" do
      should parse_url("https://skeb.jp/@foo/works/abc").into(page_url: nil)
      should parse_url("https://skeb.jp/works/abc").into(page_url: nil)
    end
  end
end
