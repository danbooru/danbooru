require "test_helper"

module Source::Tests::URL
  class ToyhouseUrlTest < ActiveSupport::TestCase
    context "Toyhouse URLs" do
      should be_image_url(
        "https://f2.toyhou.se/file/f2-toyhou-se/thumbnails/58037599_Ov5.png",
        "https://f2.toyhou.se/file/f2-toyhou-se/images/58037599_Ov5j4w66lQRw9G4.png",
        "https://f2.toyhou.se/file/f2-toyhou-se/watermarks/73741617_fFIUcJscE.png",
        "https://f2.toyhou.se/file/f2-toyhou-se/characters/19108771?1670101610",
        "https://file.toyhou.se/images/2362055_rxkHiEqZOFFaOtX.png",
        "https://file.toyhou.se/characters/654769?1480733146",
      )

      should be_page_url(
        "https://toyhou.se/~images/58037599",
        "https://toyhou.se/2712983.cudlil/19136842.reference-sheet/73741617",
        "https://toyhou.se/2712983.cudlil/19136842.reference-sheet#73741617",
        "https://toyhou.se/2712983.cudlil/19136842.reference-sheet",
        "https://toyhou.se/19108771.june-human-/58037599",
        "https://toyhou.se/19108771.june-human-#58037599",
        "https://toyhou.se/19108771.june-human-/gallery",
        "https://toyhou.se/19108771.june-human-",
        "https://toyhou.se/427Deer#55232380",
        "https://toyhou.se/~forums/71.art-marketplace/36671.-c-o-m-m-i-s-s-i-o-n-open-",
      )

      should be_profile_url(
        "https://toyhou.se/427Deer",
        "https://toyhou.se/427Deer/characters",
        "https://toyhou.se/lilcudds/characters/folder:539748",
      )

      should be_bad_source(
        "https://toyhou.se/~forums/71.art-marketplace",
      )
    end

    should parse_url("https://toyhou.se/~forums/71.art-marketplace/36671.-c-o-m-m-i-s-s-i-o-n-open-").into(
      board_id: "71",
      board_name: "art-marketplace",
      forum_id: "36671",
      forum_name: "-c-o-m-m-i-s-s-i-o-n-open-",
      page_url: "https://toyhou.se/~forums/71.art-marketplace/36671.-c-o-m-m-i-s-s-i-o-n-open-",
    )

    should parse_url("https://f2.toyhou.se/file/f2-toyhou-se/thumbnails/58037599_Ov5.png").into(site_name: "Toyhouse")

    context "Malformed URLs" do
      should parse_url("https://toyhou.se/~images/abc").into(page_url: nil)
    end

    should parse_url("https://f2.toyhou.se/foo").into(username: nil, profile_url: nil)
    should parse_url("https://toyhou.se/~account/login", "https://toyhou.se/~browse").into(profile_url: nil, bad_source?: true)
  end
end
