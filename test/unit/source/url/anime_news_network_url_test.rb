require "test_helper"

module Source::Tests::URL
  class AnimeNewsNetworkUrlTest < ActiveSupport::TestCase
    context "AnimeNewsNetwork URLs" do
      should parse_url("https://www.animenewsnetwork.com/encyclopedia/people.php?id=17056").into(
        site_name: "Anime News Network",
        profile_url: "https://www.animenewsnetwork.com/encyclopedia/people.php?id=17056",
      )
    end

    should parse_url("https://www.animenewsnetwork.com/encyclopedia/people.php?id=1%26x%3Dy%23z").into(profile_url: nil)
  end
end
