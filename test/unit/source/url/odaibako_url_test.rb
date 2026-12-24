require "test_helper"

module Source::Tests::URL
  class OdaibakoUrlTest < ActiveSupport::TestCase
    context "Odaibako URLs" do
      should be_image_url(
        "https://ccs.odaibako.net/w=1600/post_images/aaaaaariko/c126b4961cea4a1c9ae016e224db2a62.jpeg.webp",
        "https://ccs.odaibako.net/w=1600/post_images/aaaaaariko/c126b4961cea4a1c9ae016e224db2a62.jpeg",
        "https://ccs.odaibako.net/_/post_images/aaaaaariko/c126b4961cea4a1c9ae016e224db2a62.jpeg",
      )

      should be_page_url(
        "https://odaibako.net/odais/d811a8ae-cc45-4922-9652-d2dcfb9d3492",
        "https://odaibako.net/posts/01923bc559bc0fd9ac983610d654ea2d",
      )

      should be_profile_url(
        "https://odaibako.net/u/aaaaaariko",
      )

      should parse_url("https://odaibako.net/u/aaaaaariko").into(
        profile_url: "https://odaibako.net/u/aaaaaariko",
      )

      should parse_url("https://ccs.odaibako.net/w=1600/post_images/aaaaaariko/c126b4961cea4a1c9ae016e224db2a62.jpeg.webp").into(full_image_url: "https://ccs.odaibako.net/_/post_images/aaaaaariko/c126b4961cea4a1c9ae016e224db2a62.jpeg")
      should parse_url("https://odaibako.net/u/kyou1999080").into(full_image_url: nil, page_url: nil)
    end

    should parse_url("https://ccs.odaibako.net/w=1600/post_images/aaaaaariko/c126b4961cea4a1c9ae016e224db2a62.jpeg.webp").into(site_name: "Odaibako")

    should parse_url("https://odaibako.net/odais/foo").into(page_url: nil)
    should parse_url("https://odaibako.net/posts/foo").into(page_url: nil)
  end
end
