require "test_helper"

module Source::Tests::URL
  class HitomiUrlTest < ActiveSupport::TestCase
    context "Hitomi URLs" do
      should parse_url("https://aa.hitomi.la/galleries/883451/t_rena1g.png").into(
        page_url: "https://hitomi.la/galleries/883451.html",
      )

      should parse_url("https://la.hitomi.la/galleries/1054851/001_main_image.jpg").into(
        page_url: "https://hitomi.la/reader/1054851.html#1",
      )
    end

    should parse_url("https://aa.hitomi.la/galleries/883451/t_rena1g.png").into(site_name: "Hitomi")

    should parse_url("https://aa.hitomi.la/galleries/abc/t_rena1g.png").into(page_url: nil)

    should parse_url("https://hitomi.la/galleries/883451.html").into(page_url: nil, bad_source?: true)
    should parse_url("https://hitomi.la/reader/1054851.html#1").into(page_url: "https://hitomi.la/reader/1054851.html#1", bad_source?: false)
    should parse_url("https://hitomi.la/reader/1054851.html").into(page_url: nil)
    should parse_url("https://hitomi.la/reader/1054851.html#foo").into(page_url: nil)
    should parse_url("https://hitomi.la/reader/1054851%FF.html#1").into(page_url: nil)
    should parse_url("https://HITOMI.LA/reader/1054851.html#1").into(page_url: "https://hitomi.la/reader/1054851.html#1")
    should parse_url("https://hitomi.la/galleries/abc.html").into(page_url: nil)
    should parse_url("https://hitomi.la/reader/..html").into(page_url: nil)
  end
end
