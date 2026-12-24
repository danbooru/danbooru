require "test_helper"

module Source::Tests::URL
  class NaverBlogUrlTest < ActiveSupport::TestCase
    context "NaverBlog URLs" do
      should be_page_url(
        "https://blog.naver.com/kkid9624/223421884109",
        "https://m.blog.naver.com/goam2/221647025085",
        "https://m.blog.naver.com/PostView.naver?blogId=fishtailia&logNo=223434964582",
      )

      should be_profile_url(
        "https://blog.naver.com/yanusunya",
        "https://m.blog.naver.com/goam2?tab=1",
        "https://m.blog.naver.com/rego/BlogUserInfo.naver?blogId=fishtailia",
        "https://blog.naver.com/PostList.naver?blogId=yanusunya&categoryNo=86&skinType=&skinId=&from=menu&userSelectMenu=true",
        "https://blog.naver.com/NBlogTop.naver?isHttpsRedirect=true&blogId=mgrtt3132003",
        "https://blog.naver.com/prologue/PrologueList.nhn?blogId=tobsua",
        "https://blog.naver.com/profile/intro.naver?blogId=rlackswnd58",
        "https://rss.blog.naver.com/yanusunya.xml",
        "https://mirun2.blog.me",
      )

      should parse_url("http://mblogthumb4.phinf.naver.net/20140302_211/ttlyoung333_1393761808293P7TKj_JPEG/17.jpg?type=w2").into(full_image_url: "http://blogfiles.naver.net/20140302_211/ttlyoung333_1393761808293P7TKj_JPEG/17.jpg")

      should parse_url("https://blogpfthumb-phinf.pstatic.net/MjAyMzAzMThfMzIg/MDAxNjc5MDY4MjkxNzUz.ODdLT6VGaauXq9.PNG.kkid9624/profile.PNG?type=s1").into(image_url?: true, full_image_url: "https://blogpfthumb-phinf.pstatic.net/MjAyMzAzMThfMzIg/MDAxNjc5MDY4MjkxNzUz.ODdLT6VGaauXq9.PNG.kkid9624/profile.PNG")
    end

    should parse_url("https://blog.naver.com/kkid9624/223421884109").into(site_name: "Naver Blog")

    should parse_url("https://m.blog.naver.com/PostView.naver?blogId=fishtailia&logNo=223434964582").into(username: "fishtailia", post_id: "223434964582")
    should parse_url("https://m.blog.naver.com/PostView.naver?blogId=../x&logNo=1?x=1").into(username: nil, post_id: nil)

    should parse_url("https://blog.naver.com/PostList.naver?blogId=%FF").into(username: nil, profile_url: nil)

    should parse_url("https://m.blog.naver.com/rego/BlogUserInfo.naver?blogId=fishtailia").into(username: "fishtailia", profile_url: "https://blog.naver.com/fishtailia")
    should parse_url("https://blog.naver.com/profile/intro.naver?blogId=rlackswnd58").into(username: "rlackswnd58", profile_url: "https://blog.naver.com/rlackswnd58")
  end
end
