require "test_helper"

module Source::Tests::URL
  class TwitterUrlTest < ActiveSupport::TestCase
    context "Twitter URLs" do
      should be_image_url(
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg:small",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg:orig",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg&name=900x900",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg&name=orig",
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696",
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696/600x200",
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696/1500x500",
        "https://pbs.twimg.com/tweet_video_thumb/ETkN_L3X0AMy1aT.jpg",
        "https://pbs.twimg.com/ext_tw_video_thumb/1243725361986375680/pu/img/JDA7g7lcw7wK-PIv.jpg",
        "https://pbs.twimg.com/amplify_video_thumb/1215590775364259840/img/lolCkEEioFZTb5dl.jpg",
        "https://pbs.twimg.com/ad_img/1415875929608396801/pklSzcPz?format=jpg&name=small",
      )

      should be_image_sample(
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg:small",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg&name=900x900",
        "https://pbs.twimg.com/tweet_video_thumb/ETkN_L3X0AMy1aT.jpg",
        "https://pbs.twimg.com/ext_tw_video_thumb/1243725361986375680/pu/img/JDA7g7lcw7wK-PIv.jpg",
        "https://pbs.twimg.com/amplify_video_thumb/1215590775364259840/img/lolCkEEioFZTb5dl.jpg",
        "https://pbs.twimg.com/profile_images/1425792004877733891/UM8s9d2x_400x400.png",
        "https://pbs.twimg.com/profile_images/417182061145780225/ttN6_CSs_normal.jpeg",
        "https://pbs.twimg.com/profile_images/417182061145780225/ttN6_CSs_400x400.jpeg",
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696",
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696/600x200",
      )

      should be_page_url(
        "https://twitter.com/i/status/1261877313349640194",
        "https://twitter.com/i/web/status/1261877313349640194",
        "https://twitter.com/BOW999/status/1261877313349640194",
        "https://twitter.com/BOW999/statuses/1261877313349640194",
        "https://twitter.com/BOW999/status/1261877313349640194/photo/1",
        "https://twitter.com/BOW999/status/1261877313349640194?s=19",
        "https://twitter.com/@BOW999/status/1261877313349640194",
        "https://x.com/i/status/1261877313349640194",
        "https://x.com/i/web/status/1261877313349640194",
        "https://x.com/BOW999/status/1261877313349640194",
        "https://x.com/BOW999/statuses/1261877313349640194",
        "https://vxtwitter.com/i/status/1261877313349640194",
        "https://vxtwitter.com/i/web/status/1261877313349640194",
        "https://vxtwitter.com/@BOW999/status/1261877313349640194",
        "https://fxtwitter.com/i/status/1261877313349640194",
        "https://fxtwitter.com/i/web/status/1261877313349640194",
        "https://fxtwitter.com/@BOW999/status/1261877313349640194",
      )

      should be_profile_url(
        "https://www.twitter.com/irt_5433",
        "https://www.twitter.com/@irt_5433",
        "https://www.twitter.com/irt_5433/likes",
        "https://twitter.com/intent/user?user_id=1485229827984531457",
        "https://twitter.com/intent/user?screen_name=ryuudog_NFT",
        "https://twitter.com/i/user/889592953",
        "https://x.com/irt_5433",
        "https://x.com/intent/user?user_id=1485229827984531457",
        "https://x.com/intent/user?screen_name=ryuudog_NFT",
        "https://x.com/i/user/889592953",
        "https://vxtwitter.com/irt_5433",
        "https://vxtwitter.com/intent/user?user_id=1485229827984531457",
        "https://vxtwitter.com/intent/user?screen_name=ryuudog_NFT",
        "https://vxtwitter.com/i/user/889592953",
        "https://fxtwitter.com/irt_5433",
        "https://fxtwitter.com/intent/user?user_id=1485229827984531457",
        "https://fxtwitter.com/intent/user?screen_name=ryuudog_NFT",
        "https://fxtwitter.com/i/user/889592953",
      )

      should be_secondary_url(
        "https://twitter.com/intent/user?user_id=1485229827984531457",
        "https://twitter.com/i/user/889592953",
        "https://x.com/i/user/889592953",
      )

      should_not be_secondary_url(
        "https://x.com/irt_5433",
        "https://twitter.com/intent/user?screen_name=ryuudog_NFT",
      )

      should_not be_image_sample(
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg:orig",
        "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg&name=orig",
        "https://pbs.twimg.com/tweet_video_thumb/ETkN_L3X0AMy1aT.jpg:orig",
        "https://pbs.twimg.com/ext_tw_video_thumb/1243725361986375680/pu/img/JDA7g7lcw7wK-PIv.jpg:orig",
        "https://pbs.twimg.com/amplify_video_thumb/1215590775364259840/img/lolCkEEioFZTb5dl.jpg:orig",
        "https://pbs.twimg.com/profile_images/417182061145780225/ttN6_CSs.jpeg",
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696/1500x500",
        "https://twitter.com/i/status/1261877313349640194",
      )

      should_not be_page_url(
        "https://twitter.com/home",
        "https://t.co/Dxn7CuVErW",
        "https://pic.twitter.com/Dxn7CuVErW",
      )

      should_not be_bad_link(
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696",
        "https://twitter.com/merry_bongbong/header_photo",
      )

      should_not be_bad_source(
        "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696",
        "https://twitter.com/merry_bongbong/header_photo",
      )

      should be_bad_source(
        "https://t.co/Dxn7CuVErW",
        "https://pic.twitter.com/Dxn7CuVErW",
        "https://pic.x.com/Dxn7CuVErW",
      )

      should parse_url("https://twitter.com/i/status/1261877313349640194").into(username: nil)
      should parse_url("https://twitter.com/i/web/status/1261877313349640194").into(username: nil)
      should parse_url("https://t.co/Dxn7CuVErW").into(username: nil)
      should parse_url("https://pic.twitter.com/Dxn7CuVErW").into(username: nil)
      should parse_url("https://twitter.com/BOW999/status/1261877313349640194").into(username: "BOW999")
      should parse_url("https://twitter.com/@BOW999/status/1261877313349640194").into(username: "BOW999")
      should parse_url("https://twitter.com/@BOW999").into(username: "BOW999")

      should parse_url("https://fixvx.com/BOW999/status/1261877313349640194").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://fixupx.com/BOW999/status/1261877313349640194").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://twittpr.com/BOW999/status/1261877313349640194").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://fxtwitter.com/BOW999/status/1261877313349640194.jpg").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://nitter.net/BOW999/status/1261877313349640194").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://nitter.poast.org/BOW999/status/1261877313349640194").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://xcancel.com/BOW999/status/1261877313349640194").into(
        page_url: "https://x.com/BOW999/status/1261877313349640194",
      )

      should parse_url("https://x.com/intent/favorite?tweet_id=2020838133525520807").into(
        page_url: "https://x.com/i/web/status/2020838133525520807",
      )

      should parse_url("https://x.com/intent/retweet?tweet_id=2020838133525520807").into(
        page_url: "https://x.com/i/web/status/2020838133525520807",
      )

      should parse_url("https://video.twimg.com/tweet_video/E_8lAMJUYAIyenr.mp4").into(
        parsed_date: Time.utc(2021, 9, 23, 5, 29, 9, 578_000),
      )

      should parse_url("https://video.twimg.com/ext_tw_video/1496554514312269828/pu/vid/960x720/wiC1XIw8QehhL5JL.mp4?tag=12").into(
        parsed_date: Time.utc(2022, 2, 23, 18, 36, 15, 507_000),
      )

      should parse_url("https://video.twimg.com/amplify_video/1215590775364259840/vid/1280x720/wE6Ngd7-JPw5vCZP.mp4?tag=13").into(
        parsed_date: Time.utc(2020, 1, 10, 11, 6, 40, 88_000),
      )

      should parse_url("https://si0.twimg.com/profile_background_images/378800000179574457/3UC-Xcnj.jpeg").into(
        parsed_date: Time.utc(2013, 9, 14, 8, 38, 52, 463_000),
      )

      should parse_url("https://pbs.twimg.com/media/EAjc-OWVAAAxAgQ.jpg").into(
        parsed_date: Time.utc(2019, 7, 28, 9, 54, 39, 63_000),
      )

      should parse_url("https://pbs-0.twimg.com/media/C9xkZf7UMAEbsf7.jpg").into(
        parsed_date: Time.utc(2017, 4, 19, 12, 10, 4, 604_000),
      )

      should parse_url("https://pbs.twimg.com/profile_images/378800000407443399/86afa3ac94a11ecd1ea585e987f65a83.jpeg").into(
        full_image_url: "https://pbs.twimg.com/profile_images/378800000407443399/86afa3ac94a11ecd1ea585e987f65a83.jpeg",
        image_sample?: false,
      )

      should parse_url("https://pbs.twimg.com/profile_images/378800000407443399/86afa3ac94a11ecd1ea585e987f65a83_normal.jpeg").into(
        full_image_url: "https://pbs.twimg.com/profile_images/378800000407443399/86afa3ac94a11ecd1ea585e987f65a83.jpeg",
        image_sample?: true,
      )

      should parse_url("https://a2.twimg.com/profile_images/1210943186/KABABABABA.jpg").into(
        page_url: nil,
        profile_url: nil,
      )

      should parse_url("https://t.co/Dxn7CuVErW").into(extractor_class: Source::Extractor::URLShortener)
      should parse_url("https://x.com/motty08111213/status/943446161586733056").into(extractor_class: Source::Extractor::Twitter)
      should parse_url("https://pbs.twimg.com/profile_banners/780804311529906176/1475001696/600x200").into(parsed_date: Time.at(1_475_001_696).utc)
      should parse_url("https://x.com/jack/status/20").into(status_id: "20", parsed_date: nil)
      should parse_url("https://x.com/motty08111213").into(parsed_date: nil)
      should parse_url("https://pbs.twimg.com/ad_img/1415875929608396801/pklSzcPz?format=jpg").into(full_image_url: "https://pbs.twimg.com/ad_img/1415875929608396801/pklSzcPz?format=jpg&name=orig")

      should parse_url("https://x.com/i/communities/1493446837214187523").into(page_url: nil, profile_url: nil)
      should parse_url("https://x.com/i/lists/1493446837214187523").into(page_url: nil, profile_url: nil)
    end

    should parse_url("https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg").into(site_name: "Twitter")

    context "Malformed URLs" do
      should parse_url("https://pbs.twimg.com/media/:").into(full_image_url: nil)
      should parse_url("https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb").into(full_image_url: nil)
      should parse_url("https://pbs.twimg.com/tweet_video_thumb/:orig").into(full_image_url: nil)
      should parse_url("https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb?format=jpg%3Fx%3D").into(full_image_url: nil)
      should parse_url("https://pbs.twimg.com/ad_img/1415875929608396801/pklSzcPz?format=jpg%26name%3Dsmall%23").into(full_image_url: nil)
      should parse_url("https://x.com/intent/user?screen_name=foo%2Fstatus%2F123").into(profile_url: nil)
      should parse_url("https://x.com/intent/favorite?tweet_id=1%23x").into(page_url: nil)
      should parse_url("https://x.com/foo/status/abc").into(page_url: nil)
      should parse_url("https://x.com/i/web/status/abc").into(page_url: nil)
      should parse_url("https://x.com/i/web/status/1.2.3").into(page_url: nil)
    end

    should parse_url("https://twitter.com/intent/user?user_id=%FF").into(user_id: nil, profile_url: nil)

    should parse_url("http://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg:small").into(full_image_url: "https://pbs.twimg.com/media/EBGbJe_U8AA4Ekb.jpg:orig")
    should parse_url("http://pbs.twimg.com/profile_banners/780804311529906176/1475001696/600x200").into(full_image_url: "https://pbs.twimg.com/profile_banners/780804311529906176/1475001696/1500x500")
    should parse_url("http://pbs.twimg.com/ad_img/1415875929608396801/pklSzcPz?format=jpg&name=small").into(full_image_url: "https://pbs.twimg.com/ad_img/1415875929608396801/pklSzcPz?format=jpg&name=orig")

    should parse_url("https://twitter.com/hashtag/foo").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/settings/profile").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/login").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/logout").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/signup").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/compose/tweet").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/share").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/account/access").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/Search").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/HOME").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/foo.bar").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/abcdefghijklmnopq").into(username: nil, profile_url: nil)
    should parse_url("https://twitter.com/abcdefghijklmno").into(username: "abcdefghijklmno", profile_url: "https://x.com/abcdefghijklmno")

    should parse_url("https://twitter.com/i/user/abc").into(profile_url: nil)
  end
end
