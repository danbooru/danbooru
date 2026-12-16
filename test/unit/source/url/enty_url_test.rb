require "test_helper"

module Source::Tests::URL
  class EntyUrlTest < ActiveSupport::TestCase
    context "Enty URLs" do
      should be_image_url(
        "https://img01.enty.jp/uploads/post/thumbnail/141598/post_show_b6c7d85c-b63c-4950-9152-e4bf30678022.png",
        "https://img01.enty.jp/uploads/ckeditor/pictures/194353/content_20211227_130_030_100.png",
        "https://entyjp.s3-ap-northeast-1.amazonaws.com/uploads/post/attachment/141598/20211227_130_030_100.png?X-Amz-Algorithm=AWS4-HMAC-SHA256&X-Amz-Credential=AKIAIMO6YQGDXLXXJKQA%2F20230214%2Fap-northeast-1%2Fs3%2Faws4_request&X-Amz-Date=20221225T003003Z&X-Amz-Expires=900&X-Amz-SignedHeaders=host&X-Amz-Signature=0ecb359544a7c8a3569aef5162e482664e1c7d98412dfdd445851e3db11523f8",
        "https://img01.enty.jp/uploads/entertainer/wallpaper/2044/post_show_enty_top.png",
      )

      should be_page_url(
        "https://enty.jp/posts/141598",
        "https://enty.jp/en/posts/141598",
        "https://enty.jp/posts/141598?ref=newest_post_pc",
      )

      should be_profile_url(
        "https://enty.jp/kouyoumatsunaga?active_tab=posts#2",
      )
    end

    should parse_url("https://img01.enty.jp/uploads/post/thumbnail/141598/post_show_b6c7d85c-b63c-4950-9152-e4bf30678022.png").into(site_name: "Enty")

    should parse_url("https://enty.jp/kouyoumatsunaga").into(username: "kouyoumatsunaga", profile_url: "https://enty.jp/kouyoumatsunaga")
    should parse_url("https://enty.jp/en/kouyoumatsunaga").into(username: "kouyoumatsunaga", profile_url: "https://enty.jp/kouyoumatsunaga")
    should parse_url("https://enty.jp/ranking").into(username: nil, profile_url: nil)
    should parse_url("https://enty.jp/Ranking").into(username: nil, profile_url: nil)
    should parse_url("https://enty.jp/en/ranking").into(username: nil, profile_url: nil)
    should parse_url("https://enty.jp/en").into(username: nil, profile_url: nil)

    should parse_url("https://enty.jp/ja").into(username: nil, profile_url: nil)
    should parse_url("https://enty.jp/ja/kouyoumatsunaga").into(username: "kouyoumatsunaga", profile_url: "https://enty.jp/kouyoumatsunaga")
    should parse_url("https://www.enty.jp/kouyoumatsunaga").into(username: "kouyoumatsunaga", profile_url: "https://enty.jp/kouyoumatsunaga")
    should parse_url("https://enty.jp/uploads").into(username: nil, profile_url: nil)
    should parse_url("https://img01.enty.jp/foo").into(username: nil, profile_url: nil)

    should parse_url("https://enty.jp/v-mag").into(username: "v-mag", profile_url: "https://enty.jp/v-mag")
    should parse_url("https://enty.jp/foo%3F").into(username: nil, profile_url: nil)
    should parse_url("https://enty.jp/en/..%2Ffoo").into(username: nil, profile_url: nil)
    should parse_url("https://enty.jp/posts/new").into(page_url: nil, bad_source?: true)
    should parse_url("https://enty.jp/ja/posts/new").into(page_url: nil, bad_source?: true)
  end
end
