require "test_helper"

module Source::Tests::URL
  class ItakuUrlTest < ActiveSupport::TestCase
    context "Itaku URLs" do
      should be_image_url(
        "https://itaku.ee/api/media_2/profile_pics/profile_pics/pfp9_kI67Jq5_oyZ4mO8/sm.jpg",
        "https://itaku.ee/api/media_2/cover_pics/Banner3_plain_5T9aMBP.png",
        "https://itaku.ee/api/media_2/gallery_imgs/1869351-1.output_1VWokMA/xl.jpg",
        "https://itaku.ee/api/media_2/gallery_imgs/1869351-1.output_1VWokMA.png",
        "https://itaku.ee/api/media/gallery_imgs/IMG_2679_3GtFUgB.png",
        "https://itaku.ee/api/media/gallery_vids/Final_16-9_ckftagX.mp4",
      )

      should be_page_url(
        "https://itaku.ee/images/812661",
        "https://itaku.ee/posts/130073",
        "https://itaku.ee/commissions/1755",
        "https://itaku.ee/api/commissions/1755/",
        "https://itaku.ee/api/galleries/images/812661/comments/",
        "https://itaku.ee/api/posts/130073/comments/",
      )

      should be_profile_url(
        "https://itaku.ee/profile/advosart",
        "https://itaku.ee/profile/advosart/gallery",
      )

      should parse_url("https://itaku.ee/images/77775").into(profile_url: nil)
    end

    should parse_url("https://itaku.ee/api/media_2/profile_pics/profile_pics/pfp9_kI67Jq5_oyZ4mO8/sm.jpg").into(site_name: "Itaku")

    should parse_url("https://itaku.ee/images/abc").into(page_url: nil)

    should parse_url("https://itaku.ee/api/media/gallery_imgs/IMG_2679_3GtFUgB.png").into(
      file_id: "3GtFUgB",
      full_image_url: "https://itaku.ee/api/media/gallery_imgs/IMG_2679_3GtFUgB.png",
    )
    should parse_url("https://itaku.ee/api/media_2/gallery_imgs/1869351-1.output_1VWokMA.png").into(
      file_id: "1VWokMA",
      full_image_url: "https://itaku.ee/api/media_2/gallery_imgs/1869351-1.output_1VWokMA.png",
    )
    should parse_url("https://itaku.ee/api/media/gallery_vids/Final_16-9_ckftagX.mp4").into(
      file_id: "ckftagX",
      full_image_url: "https://itaku.ee/api/media/gallery_vids/Final_16-9_ckftagX.mp4",
    )
  end
end
