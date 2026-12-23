require "test_helper"

module Source::Tests::URL
  class PoipikuUrlTest < ActiveSupport::TestCase
    context "Poipiku URLs" do
      should be_image_url(
        "https://cdn.poipiku.com/009416896/010718302_023702506_X5LNftu5w.jpeg?Expires=XXX&Signature=XXX&Key-Pair-Id=XXX",
        "https://cdn.poipiku.com/009416896/010718302_023702506_X5LNftu5w.jpeg_640.jpg",
        "https://cdn.poipiku.com/009416896/010718302_W0EFku4aW.jpeg?Expires=XXX&Signature=XXX&Key-Pair-Id=XXX",
        "https://cdn.poipiku.com/009416896/010718302_W0EFku4aW.jpeg_640.jpg",
        "https://cdn.poipiku.com/000003310/000007036.jpeg?Expires=XXX&Signature=XXX&Key-Pair-Id=XXX",
        "https://img.poipiku.com/user_img02/006849873/008271386_016865825_S968sAh7Y.jpeg_640.jpg",
        "https://img.poipiku.com/user_img03/000020566/007185704_nb1cTuA1I.jpeg_640.jpg ",
        "https://img.poipiku.com/user_img02/000003310/000007036.jpeg_640.jpg ",
        "https://img-org.poipiku.com/user_img02/006849873/008271386_016865825_S968sAh7Y.jpeg",
        "https://img-org.poipiku.com/user_img03/000020566/007185704_nb1cTuA1I.jpeg ",
        "https://img-org.poipiku.com/user_img02/000003310/000007036.jpeg ",
      )

      should be_page_url(
        "https://poipiku.com/6849873/8271386.html",
      )

      should be_profile_url(
        "https://poipiku.com/IllustListPcV.jsp?ID=9056",
        "https://poipiku.com/IllustListGridPcV.jsp?ID=9056",
        "https://poipiku.com/6849873",
      )

      should parse_url("https://cdn.poipiku.com/009416896/010718302_W0EFku4aW.jpeg_640.jpg").into(full_image_url: "https://cdn.poipiku.com/009416896/010718302_W0EFku4aW.jpeg")
      should parse_url("https://cdn.poipiku.com/000003310/000007036.jpeg_640.jpg").into(full_image_url: "https://cdn.poipiku.com/000003310/000007036.jpeg")
      should parse_url("https://cdn.poipiku.com/000003310/000007036.jpeg_640.jpg?Expires=1700000000&Signature=abc~&Key-Pair-Id=XYZ").into(full_image_url: "https://cdn.poipiku.com/000003310/000007036.jpeg?Expires=1700000000&Signature=abc~&Key-Pair-Id=XYZ")
    end

    should parse_url("https://cdn.poipiku.com/009416896/010718302_023702506_X5LNftu5w.jpeg?Expires=XXX&Signature=XXX&Key-Pair-Id=XXX").into(site_name: "Poipiku")

    should parse_url("https://cdn.poipiku.com/abc/010718302_023702506_X5LNftu5w.jpeg").into(full_image_url: nil, page_url: nil)
    should parse_url(
      "https://cdn.poipiku.com/009416896/010718302_023702506_X5LNftu5w.jpeg?Expires=1%26a&Signature=b&Key-Pair-Id=c",
      "https://cdn.poipiku.com/009416896/010718302_023702506_X5LNftu5w.jpeg?Expires=1&Signature=%FF&Key-Pair-Id=c",
    ).into(full_image_url: "https://cdn.poipiku.com/009416896/010718302_023702506_X5LNftu5w.jpeg")
    should parse_url("https://poipiku.com/6849873/abc8271386.html").into(page_url: nil)
    should parse_url("https://poipiku.com/foo/8271386.html").into(page_url: nil)
    should parse_url("https://poipiku.com/IllustListPcV.jsp?ID=foo%3Fbar").into(profile_url: nil)
  end
end
