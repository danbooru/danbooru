require "test_helper"

module Source::Tests::URL
  class AboutMeUrlTest < ActiveSupport::TestCase
    context "About.me URLs" do
      should be_image_url(
        "https://about.me/cdn-cgi/image/q=40,dpr=2,f=auto,fit=cover,w=120,h=120,gravity=auto/https://assets.about.me/background/users/s/g/r/sgr_sk_1369590004_43.jpg",
        "https://about.me/cdn-cgi/image/q=40,dpr=2,f=auto,fit=contain,w=1200,h=1799.9100044997751/https://assets.about.me/background/users/u/dot/n/u.no_1471830904_68.jpg",
        "https://assets.about.me/background/users/w/o/k/wokada156_1411467603_49.jpg",
      )

      should be_profile_url(
        "https://about.me/u.no",
        "https://about.me/sgr_sk",
      )

      should parse_url("https://about.me/cdn-cgi/image/q=40,dpr=2,f=auto,fit=cover,w=120,h=120,gravity=auto/https://assets.about.me/background/users/s/g/r/sgr_sk_1369590004_43.jpg").into(
        profile_url: "https://about.me/sgr_sk",
      )

      should parse_url("https://about.me/cdn-cgi/image/q=40,dpr=2,f=auto,fit=contain,w=1200,h=1799.9100044997751/https://assets.about.me/background/users/u/dot/n/u.no_1471830904_68.jpg").into(
        profile_url: "https://about.me/u.no",
      )

      should parse_url("https://about.me/cdn-cgi/image/q=40").into(site_name: "About.me")
    end

    should parse_url("https://about.me/login").into(username: nil, profile_url: nil)
    should_not parse_url("https://about.me/Login").into(username: "Login")
    should parse_url("https://about.me/cdn-cgi/image/q=40,w=120/https://evil.com/x/wokada156_1411467603_49.jpg").into(full_image_url: nil, username: nil)
    should parse_url("https://about.me/cdn-cgi/image/q=40,w=120/https:/assets.about.me/background/users/w/o/k/wokada156_1411467603_49.jpg?x=1#y").into(full_image_url: "https://assets.about.me/background/users/w/o/k/wokada156_1411467603_49.jpg", username: "wokada156")
  end
end
