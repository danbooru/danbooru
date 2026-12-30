require "test_helper"

module Source::Tests::URL
  class InstagramUrlTest < ActiveSupport::TestCase
    context "Instagram URLs" do
      should be_image_url(
        "https://scontent-lga3-1.cdninstagram.com/v/t51.2885-15/sh0.08/e35/s640x640/202831473_394388808595845_6890631933098833028_n.jpg?_nc_ht=scontent-lga3-1.cdninstagram.com&_nc_cat=109&_nc_ohc=Fcle68OyC80AX8VTGxs&edm=AABBvjUBAAAA&ccb=7-4&oh=00_AT_DYX0zhyNR9vo6ZFKfXjzEWqwFLLfEd3qcpAds5KIvnA&oe=6216DDB5&_nc_sid=83d603",
        "https://instagram.fgyn2-1.fna.fbcdn.net/v/t51.2885-15/260126945_125485689990401_3753783352853967169_n.webp?stp=dst-jpg_e35_s750x750_sh0.08&_nc_ht=instagram.fgyn2-1.fna.fbcdn.net&_nc_cat=105&_nc_ohc=7njl7WM7D1cAX_oe4xv&tn=ZvUMUWKqovKgvpX-&edm=AABBvjUBAAAA&ccb=7-4&ig_cache_key=Mjc2NTM3ODUzMDE2MTA4OTMyNw==.2-ccb7-4&oh=00_AT9T3WAiFaHEf1labFFZiXHjy-8nacOA13AWl6hDEPz_EQ&oe=6230B686&_nc_sid=83d603",
      )

      should be_page_url(
        "https://www.instagram.com/p/CbDW9mVuEnn/",
        "https://www.instagram.com/reel/CV7mHEwgbeF/?utm_medium=copy_link",
        "https://www.instagram.com/tv/CMjUD1epVWW/",
        "https://www.instagram.com/peachmomoko60/p/CyyRYaBxp25/",
        "https://www.instagram.com/stories/artgerm/4020743644683831577",
        "https://www.instagram.com/stories/artgerm/4020743644683831577/",
        "https://www.instagram.com/stories/highlights/17895485201104054/",
        "https://instagr.am/p/CJVuiRZjrB9/",
      )

      should be_profile_url(
        "https://www.instagram.com/itomugi/",
        "https://www.instagram.com/stories/itomugi/",
        "https://instagr.am/Zurasuta",
        "https://www.instagram.com/uid/25025320",
      )

      should_not be_profile_url(
        "https://www.instagram.com/stories/",
        "https://www.instagram.com/stories/highlights/",
        "https://www.instagram.com/stories/highlights/17895485201104054/",
        "https://www.instagram.com/stories/artgerm/4020743644683831577",
      )

      should_not be_bad_source(
        "https://www.instagram.com/stories/artgerm/4020743644683831577",
        "https://www.instagram.com/stories/highlights/17895485201104054/",
      )

      should be_secondary_url(
        "https://www.instagram.com/uid/25025320",
      )

      should_not be_secondary_url(
        "https://www.instagram.com/itomugi/",
        "https://www.instagram.com/stories/itomugi/",
        "https://instagr.am/Zurasuta",
      )
    end

    should parse_url("https://scontent-lga3-1.cdninstagram.com/v/t51.2885-15/sh0.08/e35/s640x640/202831473_394388808595845_6890631933098833028_n.jpg?_nc_ht=scontent-lga3-1.cdninstagram.com&_nc_cat=109&_nc_ohc=Fcle68OyC80AX8VTGxs&edm=AABBvjUBAAAA&ccb=7-4&oh=00_AT_DYX0zhyNR9vo6ZFKfXjzEWqwFLLfEd3qcpAds5KIvnA&oe=6216DDB5&_nc_sid=83d603").into(site_name: "Instagram")

    should parse_url("https://www.instagram.com/stories/artgerm/4020743644683831577").into(
      username: "artgerm",
      story_id: "4020743644683831577",
      page_url: "https://www.instagram.com/stories/artgerm/4020743644683831577/",
      profile_url: "https://www.instagram.com/artgerm/",
    )

    should parse_url("https://www.instagram.com/stories/itomugi/").into(
      username: "itomugi",
      story_id: nil,
      page_url: nil,
      profile_url: "https://www.instagram.com/itomugi/",
    )

    should parse_url("https://www.instagram.com/stories/highlights/17895485201104054/").into(
      username: nil,
      story_id: nil,
      highlight_id: "17895485201104054",
      page_url: "https://www.instagram.com/stories/highlights/17895485201104054/",
      profile_url: nil,
    )

    should parse_url("https://www.instagram.com/stories/highlights/").into(
      username: nil,
      story_id: nil,
      highlight_id: nil,
      page_url: nil,
      profile_url: nil,
    )

    should parse_url("https://www.instagram.com/stories/").into(
      username: nil,
      story_id: nil,
      page_url: nil,
      profile_url: nil,
    )

    should parse_url("https://www.instagram.com/s/aGlnaGxpZ2h0OjE3ODk1NDg1MjAxMTA0MDU0").into(username: nil, profile_url: nil)
    should parse_url("https://www.instagram.com/S/aGlnaGxpZ2h0OjE3ODk1NDg1MjAxMTA0MDU0").into(username: nil, profile_url: nil)
    should parse_url("https://www.instagram.com/share/p/BAJ1b2c3d4").into(username: nil, profile_url: nil)

    should parse_url("https://www.instagram.com/p/a.b/").into(page_url: nil)
    should parse_url("https://www.instagram.com/uid/abc").into(profile_url: nil)

    should parse_url("https://www.instagram.com/reels/CV7mHEwgbeF/").into(page_url: "https://www.instagram.com/p/CV7mHEwgbeF/")

    should "not match fbcdn.net URLs without a subdomain" do
      assert_equal(false, Source::URL::Instagram.match?(Danbooru::URL.parse("https://fbcdn.net/x.jpg")))
    end

    # The canonical URL of this page is the user's Reels tab, not the reel.
    should parse_url("https://www.instagram.com/itomugi/reels/").into(page_url: nil, profile_url: "https://www.instagram.com/itomugi/")
    should parse_url("https://www.instagram.com/reels/audio/123456/").into(page_url: nil, profile_url: nil)

    should parse_url("https://help.instagram.com/477434105621119").into(username: nil, profile_url: nil)
    should parse_url("https://about.instagram.com/blog").into(username: nil, profile_url: nil)
    should parse_url("https://instagram.com/itomugi").into(username: "itomugi", profile_url: "https://www.instagram.com/itomugi/")
    should parse_url("https://m.instagram.com/itomugi").into(username: "itomugi", profile_url: "https://www.instagram.com/itomugi/")

    should parse_url("https://www.instagram.com/@itomugi/").into(profile_url: "https://www.instagram.com/itomugi/")
    should parse_url("https://www.instagram.com/@peachmomoko60/p/CyyRYaBxp25/").into(page_url: "https://www.instagram.com/p/CyyRYaBxp25/", profile_url: "https://www.instagram.com/peachmomoko60/")
    should parse_url("https://www.instagram.com/stories/@itomugi/").into(profile_url: "https://www.instagram.com/itomugi/")
    should parse_url("https://www.instagram.com/stories/@artgerm/4020743644683831577/").into(page_url: "https://www.instagram.com/stories/artgerm/4020743644683831577/", profile_url: "https://www.instagram.com/artgerm/")
    should parse_url("https://instagr.am/@Zurasuta").into(profile_url: "https://www.instagram.com/Zurasuta/")

    should parse_url("https://www.instagram.com/Adam%20kang%20art/").into(username: nil, profile_url: nil)
    should parse_url("https://www.instagram.com/..%2Ffoo").into(username: nil, profile_url: nil)
    should parse_url("https://www.instagram.com/@../").into(username: nil, profile_url: nil)
    should parse_url("https://www.instagram.com/stories/foo%3F/").into(username: nil, profile_url: nil)
    should parse_url("https://instagr.am/foo%FF").into(username: nil, profile_url: nil)
    should parse_url("https://www.instagram.com/foo%3F/p/CyyRYaBxp25/").into(username: nil, page_url: "https://www.instagram.com/p/CyyRYaBxp25/", profile_url: nil)
  end
end
