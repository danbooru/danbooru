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

      should parse_url("https://post-phinf.pstatic.net/MjAyMDAyMTVfMjQy/MDAxNTgxNzE2NTY5Njg0.ozzkHtgYHjePRKofX6NbJ_f4gA_4xha9OuLFELr9iAIg.Dm3x5uVIUY0DMlL2vf2JvT3hIucI8gE2lKnTIXcf3Awg.JPEG/%EB%8F%8C1.jpg?type=w1200").into(image_url?: true, bad_link?: true, full_image_url: "https://post-phinf.pstatic.net/MjAyMDAyMTVfMjQy/MDAxNTgxNzE2NTY5Njg0.ozzkHtgYHjePRKofX6NbJ_f4gA_4xha9OuLFELr9iAIg.Dm3x5uVIUY0DMlL2vf2JvT3hIucI8gE2lKnTIXcf3Awg.JPEG/돌1.jpg")
      should parse_url("https://post.naver.com/viewer/image.nhn?src=https://post-phinf.pstatic.net/MjAxODEyMjZfMiAg/MDAxNTQ1NzgzMzAwMDkz.uFFOHZ8HeFnn-9_qpr3kl4QAt4pvMBi1O1evmSIp8Y4g.PMJ-2dLbfuqMxzEg62Bc84vUn7v0Cjttfaxd8HaY9TIg.JPEG/%25EA%25B0%259C%25EC%259D%25B8%25EC%259E%2591_%25EB%25B8%2594%25EC%2586%258C%25EB%25A6%25B0%25EC%25A1%25B1.jpg").into(full_image_url: "https://post-phinf.pstatic.net/MjAxODEyMjZfMiAg/MDAxNTQ1NzgzMzAwMDkz.uFFOHZ8HeFnn-9_qpr3kl4QAt4pvMBi1O1evmSIp8Y4g.PMJ-2dLbfuqMxzEg62Bc84vUn7v0Cjttfaxd8HaY9TIg.JPEG/개인작_블소린족.jpg")
      should parse_url("https://post.naver.com/viewer/image.nhn?src=https%3A%2F%2Fexample.com%2F1.jpg").into(full_image_url: nil)
      should parse_url("https://naver.me/FABhCw8Z").into(extractor_class: Source::Extractor::URLShortener)
      should parse_url("https://post.naver.com/viewer/postView.naver?volumeNo=33304944&memberNo=7662880").into(extractor_class: nil, mobile_page_url: "https://m.post.naver.com/viewer/postView.naver?volumeNo=33304944&memberNo=7662880")
      should parse_url("https://post.naver.com/my.naver?memberNo=7662880").into(mobile_page_url: nil)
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
