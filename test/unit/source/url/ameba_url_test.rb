require "test_helper"

module Source::Tests::URL
  class AmebaUrlTest < ActiveSupport::TestCase
    context "Ameba URLs" do
      should be_profile_url(
        "http://marilyn77.ameblo.jp/",
        "https://ameblo.jp/g8set55679",
        "https://profile.ameba.jp/ameba/kbnr32rbfs",
      )

      should be_page_url(
        "http://ameblo.jp/hanauta-os/entry-11860045489.html",
        "https://s.ameblo.jp/hanauta-os/entry-11860045489.html",
      )

      should be_image_url(
        "http://stat.ameba.jp/user_images/20140618/04/hanauta-os/d9/9d/j/o0480069212976538309.jpg?caw=1125",
      )

      should parse_url("http://marilyn77.ameblo.jp/").into(
        username: "marilyn77",
        profile_url: "https://ameblo.jp/marilyn77",
      )

      should parse_url("https://ameblo.jp/g8set55679").into(
        username: "g8set55679",
        profile_url: "https://ameblo.jp/g8set55679",
      )

      should parse_url("http://ameblo.jp/hanauta-os/entry-11860045489.html").into(
        username: "hanauta-os",
        work_id: "11860045489",
        page_url: "https://ameblo.jp/hanauta-os/entry-11860045489.html",
        profile_url: "https://ameblo.jp/hanauta-os",
      )

      should parse_url("http://stat.ameba.jp/user_images/20130802/21/moment1849/38/bd/p").into(
        username: "moment1849",
        profile_url: "https://ameblo.jp/moment1849",
      )

      should parse_url("http://stat001.ameba.jp/user_images/20100212/15/weekend00/74/31/j/").into(
        username: "weekend00",
        profile_url: "https://ameblo.jp/weekend00",
      )

      should parse_url("https://profile.ameba.jp/ameba/kbnr32rbfs").into(
        username: "kbnr32rbfs",
        profile_url: "https://ameblo.jp/kbnr32rbfs",
      )

      should parse_url("http://s.ameblo.jp/ma-chi-no/").into(
        username: "ma-chi-no",
        profile_url: "https://ameblo.jp/ma-chi-no",
      )
    end

    should parse_url("http://marilyn77.ameblo.jp/").into(site_name: "Ameba")
    should parse_url("https://ameblo.jp/a%3Fb/entry-11860045489.html").into(work_id: nil, page_url: nil)
  end
end
