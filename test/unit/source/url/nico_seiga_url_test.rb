require "test_helper"

module Source::Tests::URL
  class NicoSeigaUrlTest < ActiveSupport::TestCase
    context "NicoSeiga URLs" do
      should be_image_url(
        "http://lohas.nicoseiga.jp/priv/3521156?e=1382558156&h=f2e089256abd1d453a455ec8f317a6c703e2cedf",
        "http://lohas.nicoseiga.jp/priv/b80f86c0d8591b217e7513a9e175e94e00f3c7a1/1384936074/3583893",
        "https://lohas.nicoseiga.jp/o/971eb8af9bbcde5c2e51d5ef3a2f62d6d9ff5552/1589933964/3583893",
        "http://seiga.nicovideo.jp/image/source?id=3312222",
        "https://seiga.nicovideo.jp/image/source/3521156",
        "https://sp.seiga.nicovideo.jp/image/source/3521156",
        "https://seiga.nicovideo.jp/image/redirect?id=3583893",
        "https://lohas.nicoseiga.jp/thumb/2163478i",
        "https://lohas.nicoseiga.jp/thumb/4744553p",
        "https://dcdn.cdn.nimg.jp/priv/62a56a7f67d3d3746ae5712db9cac7d465f4a339/1592186183/10466669",
        "https://drm.cdn.nicomanga.jp/image/d4a2faa68ec34f95497db6601a4323fde2ccd451_9537/8017978p?1570012695",
      )

      should be_page_url(
        "https://seiga.nicovideo.jp/seiga/im520647",
        "https://sp.seiga.nicovideo.jp/seiga/im3521156",
        "https://www.nicovideo.jp/watch/sm36465441",
        "https://www.nicovideo.jp/watch/nm36465441",
        "https://www.nicovideo.jp/watch/so40968812",
        "https://www.nicovideo.jp/watch/1488526447",
        "https://nicovideo.jp/watch/sm36465441",
        "https://sp.nicovideo.jp/watch/sm36465441",
        "https://embed.nicovideo.jp/watch/sm36465441",
        "https://nico.ms/im10922621",
        "https://nico.ms/sm36465441",
        "https://nico.ms/nm36465441",
        "https://nico.ms/so40968812",
        "https://nico.ms/1488526447",
        "https://seiga.nicovideo.jp/watch/mg316708",
        "https://sp.seiga.nicovideo.jp/watch/mg925907",
        "https://manga.nicovideo.jp/watch/mg566097",
        "https://sp.manga.nicovideo.jp/watch/mg925907",
        "https://nico.ms/mg310193",
      )

      should be_profile_url(
        "https://seiga.nicovideo.jp/user/illust/456831",
        "https://ext.seiga.nicovideo.jp/user/illust/20542122",
        "http://seiga.nicovideo.jp/manga/list?user_id=23839737",
        "https://www.nicovideo.jp/user/4572975",
        "https://nicovideo.jp/user/4572975",
        "https://sp.nicovideo.jp/user/4572975",
        "https://commons.nicovideo.jp/user/696839",
        "https://q.nicovideo.jp/users/18700356",
        "https://dic.nicovideo.jp/u/11141663",
        "https://3d.nicovideo.jp/users/109584",
        "https://3d.nicovideo.jp/u/siobi",
        "http://game.nicovideo.jp/atsumaru/users/7757217",
      )

      should be_secondary_url(
        "https://www.nicovideo.jp/user/4572975",
        "https://dic.nicovideo.jp/u/11141663",
      )

      should_not be_secondary_url(
        "https://seiga.nicovideo.jp/user/illust/456831",
        "https://commons.nicovideo.jp/user/696839",
        "https://3d.nicovideo.jp/users/109584",
      )

      should_not be_profile_url(
        "https://seiga.nicovideo.jp",
      )

      should parse_url("http://lohas.nicoseiga.jp/o/910aecf08e542285862954017f8a33a8c32a8aec/1433298801/4937663").into(
        page_url: "https://seiga.nicovideo.jp/seiga/im4937663",
      )

      should parse_url("https://seiga.nicovideo.jp/watch/mg316708").into(
        page_url: "https://manga.nicovideo.jp/watch/mg316708",
      )

      should parse_url("https://sp.manga.nicovideo.jp/watch/mg316708").into(
        page_url: "https://manga.nicovideo.jp/watch/mg316708",
      )

      should parse_url("https://lohas.nicoseiga.jp/thumb/1591081q").into(page_url: "https://seiga.nicovideo.jp/seiga/im1591081")
      should parse_url("https://lohas.nicoseiga.jp/thumb/4744553p").into(image_id: "4744553", page_url: nil, bad_link?: true)
      should parse_url("https://deliver.cdn.nicomanga.jp/thumb/10543313p?1592370039").into(image_id: "10543313")
      should parse_url("https://deliver.cdn.nicomanga.jp/thumb/aHR0cHM6Ly9kZWxpdmVyLmNkbi5uaWNvbWFuZ2EuanAvdGh1bWIvODEwMDk2OHA_MTU2NTY5OTg4MA.webp").into(image_id: nil, page_url: nil)
      should parse_url("https://dic.nicovideo.jp/oekaki/176310.png").into(page_url: "https://dic.nicovideo.jp/oekaki_id/176310")
      should parse_url("https://dic.nicovideo.jp/oekaki_id/340604").into(page_url: "https://dic.nicovideo.jp/oekaki_id/340604")
    end

    should parse_url("http://lohas.nicoseiga.jp/priv/3521156?e=1382558156&h=f2e089256abd1d453a455ec8f317a6c703e2cedf").into(site_name: "Nico Seiga")

    should parse_url("https://seiga.nicovideo.jp/image/source?id=3521156").into(image_id: "3521156")
    should parse_url("https://seiga.nicovideo.jp/image/source/3521156").into(image_id: "3521156")
    should parse_url("https://seiga.nicovideo.jp/image/source?id=/../../my/account").into(image_id: nil)
    should parse_url("https://seiga.nicovideo.jp/image/redirect?id=1?x=1").into(image_id: nil)
    should parse_url("https://seiga.nicovideo.jp/image/source/1&x=1").into(image_id: nil)

    should parse_url("https://seiga.nicovideo.jp/seiga/im123abc").into(page_url: nil)
    should parse_url("https://seiga.nicovideo.jp/watch/mg456xyz").into(page_url: nil)
    should parse_url("https://dcdn.cdn.nimg.jp/priv/62a56a7f67d3d3746ae5712db9cac7d465f4a339/1592186183/10466669").into(image_id: "10466669")
    should parse_url("https://seiga.nicovideo.jp/manga/list?user_id=1%26x%3D2").into(profile_url: nil)
    should parse_url("https://seiga.nicovideo.jp/user/illust/abc").into(profile_url: nil)

    should parse_url("https://nico.ms/--123").into(page_url: nil)
  end
end
