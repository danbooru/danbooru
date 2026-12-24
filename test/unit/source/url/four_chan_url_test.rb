require "test_helper"

module Source::Tests::URL
  class FourChanUrlTest < ActiveSupport::TestCase
    context "FourChan URLs" do
      should be_image_url(
        "https://i.4cdn.org/vt/1668729957824814.webm",
        "https://i.4cdn.org/vt/1668729957824814s.jpg",
        "https://is2.4chan.org/vg/1663135782567622.jpg",
        "http://is.4chan.org/vp/1483914199051.jpg",
        "http://images.4chan.org/vg/src/1378607754334.jpg",
        "http://orz.4chan.org/e/src/1202811803217.png",
        "http://zip.4chan.org/a/src/1201922408724.jpg",
        "http://cgi.4chan.org/r/src/1210870653551.jpg",
        "http://img.4chan.org/b/src/1226194386317.jpg",
        "http://cgi.4chan.org/f/src/Zone_Peach.swf",
        "https://s.4cdn.org/image/contests/4chan_vtuber_winner_2018.jpg",
      )

      should be_page_url(
        "https://boards.4channel.org/vt/thread/37293562#p37294005",
        "http://boards.4chan.org/a/res/41938201",
        "http://zip.4chan.org/jp/res/3598845.html",
        "https://boards.4chan.org/a/thread/289496352/drawthread#p289555853",
        "https://4chan.org/4channews?all#132",
        "https://4chan.org/4channews.php?all#132",
      )

      should_not be_bad_source(
        "https://4chan.org/4channews?all#132",
        "https://4chan.org/4channews.php?all#132",
      )

      should parse_url("http://zip.4chan.org/a/src/1201922408724s.jpg").into(image_type: :preview, full_image_url: nil)
      should parse_url("https://boards.4channel.org/vt/thread/37293562").into(api_url: "https://a.4cdn.org/vt/thread/37293562.json")
      should parse_url("https://i.4cdn.org/vt/1611919211191.jpg").into(api_url: nil)
    end

    should parse_url("https://i.4cdn.org/vt/1668729957824814.webm").into(site_name: "4chan")

    should parse_url("https://boards.4channel.org/vt/thread/37293562/thread-title#p37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562/thread-title#q37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562/thread-title#37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562#p37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562#q37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562/#p37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562/#q37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562/#37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("https://boards.4channel.org/vt/thread/37293562#37294005").into(page_url: "https://boards.4chan.org/vt/thread/37293562#p37294005")
    should parse_url("http://boards.4chan.org/a/res/41938201").into(page_url: "https://boards.4chan.org/a/thread/41938201")
    should parse_url("http://zip.4chan.org/jp/res/3598845.html").into(page_url: "https://boards.4chan.org/jp/thread/3598845")
    should parse_url("https://boards.4chan.org/a/thread/289496352/drawthread?x=1#p289555853").into(page_url: "https://boards.4chan.org/a/thread/289496352#p289555853")
    should parse_url("https://boards.4chan.org/a%3Fb/thread/123").into(page_url: nil)
  end
end
