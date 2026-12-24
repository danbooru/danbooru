require "test_helper"

module Source::Tests::URL
  class XfolioUrlTest < ActiveSupport::TestCase
    context "Xfolio URLs" do
      should be_image_url(
        "https://xfolio.jp/user_asset.php?id=1128032&work_id=237599&work_image_id=1128032&type=work_image",
        "https://assets.xfolio.jp/secure/1359786657/creator/28923/works/329367/1110795_YInlKKd7K0.webp?hash=lED0nzhrPMQime3xYpWixQ&expires=1797919200",
      )

      should be_page_url(
        "https://xfolio.jp/portfolio/ben1shoga/works/237599",
      )

      should be_profile_url(
        "https://xfolio.jp/portfolio/ben1shoga",
      )

      should_not be_profile_url(
        "https://xfolio.jp/",
        "https://xfolio.jp/en",
        "https://xfolio.jp/portfolio",
        "https://xfolio.jp/en/portfolio",
      )

      should parse_url("https://xfolio.jp/en/portfolio/ben1shoga/works/237599").into(
        page_url: "https://xfolio.jp/portfolio/ben1shoga/works/237599",
      )

      should parse_url("https://xfolio.jp/en/portfolio/ben1shoga").into(
        profile_url: "https://xfolio.jp/portfolio/ben1shoga",
      )

      should parse_url("https://xfolio.jp/portfolio/ben1shoga/works").into(
        profile_url: "https://xfolio.jp/portfolio/ben1shoga",
      )

      should parse_url("https://xfolio.jp/en/portfolio/ben1shoga/works").into(
        profile_url: "https://xfolio.jp/portfolio/ben1shoga",
      )

      should parse_url("https://xfolio.jp/portfolio/ben1shoga").into(
        username: "ben1shoga",
      )

      should parse_url("https://xfolio.jp/portfolio/ben1shoga/works/237599").into(
        username: "ben1shoga",
        work_id: "237599",
      )

      should parse_url("https://assets.xfolio.jp/secure/1359786657/creator/28923/works/329367/1110795_YInlKKd7K0.webp?hash=lED0nzhrPMQime3xYpWixQ&expires=1797919200").into(
        work_id: "329367",
        page_url: nil,
      )

      should parse_url("https://xfolio.jp/fullscale_image?image_id=1128032&work_id=237599").into(work_id: "237599", image_id: "1128032", page_url: nil)
    end

    should parse_url("https://xfolio.jp/user_asset.php?id=1128032&work_id=237599&work_image_id=1128032&type=work_image").into(site_name: "Xfolio")

    context "Malformed URLs" do
      should parse_url("https://xfolio.jp/portfolio/x/works/abc").into(page_url: nil)
      should parse_url("https://assets.xfolio.jp/secure/1359786657/creator/28923/works/abc/1110795_YInlKKd7K0.webp").into(work_id: nil)
    end
  end
end
