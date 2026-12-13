require "test_helper"

module Source::Tests::URL
  class NaverPostUrlTest < ActiveSupport::TestCase
    context "NaverPost URLs" do
      should be_page_url(
        "https://m.post.naver.com/viewer/postView.naver?volumeNo=33304944&memberNo=7662880",
        "https://post.naver.com/viewer/postView.nhn?volumeNo=33304944&memberNo=7662880",
      )

      should be_profile_url(
        "https://m.post.naver.com/author/board.naver?memberNo=7662880",
        "https://post.naver.com/my.nhn?memberNo=6072169",
        "https://post.naver.com/my/followingList.naver?memberNo=6072169&navigationType=push",
        "https://post.naver.com/my/like/list.naver?memberNo=6072169&navigationType=push",
        "https://post.naver.com/my/followerList.naver?followNo=6072169&navigationType=push",
        "https://post.naver.com/dltkdrlf92",
      )

      should be_bad_source(
        "https://naver.me/FABhCw8Z",
      )
    end

    should parse_url("https://m.post.naver.com/viewer/postView.naver?volumeNo=33304944&memberNo=7662880").into(site_name: "Naver Post")

    should parse_url("https://post.naver.com/viewer/postView.naver?memberNo=1%26evil%3D1&volumeNo=33304944").into(page_url: nil, profile_url: nil)
    should parse_url("https://post.naver.com/viewer/postView.naver?memberNo=7662880&volumeNo=abc").into(page_url: nil, profile_url: "https://post.naver.com/my.naver?memberNo=7662880")
    should parse_url("https://post.naver.com/my/followerList.naver?followNo=1%3Fx").into(profile_url: nil)

    should parse_url("https://post.naver.com/search/post.nhn?keyword=x").into(username: nil, profile_url: nil)
    should parse_url("https://post.naver.com/Search/post.nhn?keyword=x").into(username: nil, profile_url: nil)
    should parse_url("https://post.naver.com/viewer/image.nhn?src=https%3A%2F%2Fi.pximg.net%2Fimg-original%2Fimg%2F2014%2F10%2F03%2F18%2F10%2F20%2F46324488_p0.png").into(full_image_url: nil)
  end
end
