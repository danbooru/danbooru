require "test_helper"

module Source::Tests::Extractor
  class TumblrExtractorTest < ActiveSupport::ExtractorTestCase
    setup do
      skip "Tumblr key is not configured" unless Source::Extractor::Tumblr.enabled?
    end

    context "A *.media.tumblr.com/$hash/tumblr_$id_$size.jpg URL (1)" do
      strategy_should_work(
        "https://78.media.tumblr.com/7c4d2c6843466f92c3dd0516e749ec35/tumblr_orwwptNBCE1wsfqepo2_540.jpg",
        image_urls: %w[https://media.tumblr.com/7c4d2c6843466f92c3dd0516e749ec35/tumblr_orwwptNBCE1wsfqepo2_1280.jpg],
        media_files: [{ file_size: 10_129 }],
        page_url: "https://noizave.tumblr.com/post/162094447052",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["tag1", "https://tumblr.com/tagged/tag1"],
          ["tag2", "https://tumblr.com/tagged/tag2"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          description

          "#tag1":[https://tumblr.com/tagged/tag1] "#tag2":[https://tumblr.com/tagged/tag2]
        EOS
      )
    end

    context "A *.media.tumblr.com/$hash/tumblr_$id_$size.jpg URL (2)" do
      strategy_should_work(
        "https://24.media.tumblr.com/fc328250915434e66e8e6a92773f79d0/tumblr_mf4nshfibc1s0oswoo1_500.jpg",
        image_urls: %w[https://media.tumblr.com/fc328250915434e66e8e6a92773f79d0/tumblr_mf4nshfibc1s0oswoo1_1280.jpg],
        media_files: [{ file_size: 113_909 }],
        page_url: "https://nagian.tumblr.com/post/38061868112",
        profile_url: "https://nagian.tumblr.com",
        profile_urls: %w[https://nagian.tumblr.com https://www.tumblr.com/blog/view/t:GTTZPyVdPg0FbtDTDrhR1A],
        display_name: nil,
        username: "nagian",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "ゆいあず",
      )
    end

    context "A *.media.tumblr.com/$hash/tumblr_$id_$size.png URL" do
      strategy_should_work(
        "https://64.media.tumblr.com/3bbfcbf075ddf969c996641b264086fd/tumblr_os2buiIOt51wsfqepo1_400.png",
        image_urls: %w[https://media.tumblr.com/3bbfcbf075ddf969c996641b264086fd/tumblr_os2buiIOt51wsfqepo1_1280.png],
        media_files: [{ file_size: 3_652 }],
        page_url: "https://noizave.tumblr.com/post/162206271767",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["tag", "https://tumblr.com/tagged/tag"],
          ["red hair", "https://tumblr.com/tagged/red%20hair"],
          ["red-hair", "https://tumblr.com/tagged/red-hair"],
          ["red_hair", "https://tumblr.com/tagged/red_hair"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          h2. header

          [hr]

          plain [b]bold[/b] [i]italics[/i] [s]strike[/s]

          1. one
          2. two

          * one

          ** two

          [quote]
          quote
          [/quote]

          "link":[http://www.google.com]

          "#tag":[https://tumblr.com/tagged/tag] "#red hair":[https://tumblr.com/tagged/red%20hair] "#red-hair":[https://tumblr.com/tagged/red-hair] "#red_hair":[https://tumblr.com/tagged/red_hair]
        EOS
      )
    end

    context "A *.media.tumblr.com/$hash/tumblr_$id_rN_$size.gif URL" do
      strategy_should_work(
        "https://33.media.tumblr.com/4b7fecf9a5a8284fbaefb051a2369b55/tumblr_npozqfwc9h1rt6u7do1_r1_500.gif",
        image_urls: %w[https://media.tumblr.com/4b7fecf9a5a8284fbaefb051a2369b55/tumblr_npozqfwc9h1rt6u7do1_r1_1280.gif],
        media_files: [{ file_size: 1_234_017 }],
        page_url: "https://jonroru.tumblr.com/post/121126557895",
        profile_url: "https://jonroru.tumblr.com",
        profile_urls: %w[https://jonroru.tumblr.com https://www.tumblr.com/blog/view/t:FNJgmeeUQTvAtz6Fah5D6Q],
        display_name: nil,
        username: "jonroru",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["splatoon", "https://tumblr.com/tagged/splatoon"],
          ["pixel art", "https://tumblr.com/tagged/pixel%20art"],
          ["inkling", "https://tumblr.com/tagged/inkling"],
          ["super nes", "https://tumblr.com/tagged/super%20nes"],
          ["animation", "https://tumblr.com/tagged/animation"],
          ["nintendo", "https://tumblr.com/tagged/nintendo"],
          ["wiiu", "https://tumblr.com/tagged/wiiu"],
          ["gaming", "https://tumblr.com/tagged/gaming"],
          ["gif", "https://tumblr.com/tagged/gif"],
          ["animated gif", "https://tumblr.com/tagged/animated%20gif"],
          ["saltspray rig", "https://tumblr.com/tagged/saltspray%20rig"],
          ["ink", "https://tumblr.com/tagged/ink"],
          ["i'm a kid now", "https://tumblr.com/tagged/i'm%20a%20kid%20now"],
          ["i'm a squid now", "https://tumblr.com/tagged/i'm%20a%20squid%20now"],
          ["squid", "https://tumblr.com/tagged/squid"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [b]“SPLATOON SUPER NES VERSION (or more like GBA according to some XD)”[/b]

          "#splatoon":[https://tumblr.com/tagged/splatoon] "#pixel art":[https://tumblr.com/tagged/pixel%20art] "#inkling":[https://tumblr.com/tagged/inkling] "#super nes":[https://tumblr.com/tagged/super%20nes] "#animation":[https://tumblr.com/tagged/animation] "#nintendo":[https://tumblr.com/tagged/nintendo] "#wiiu":[https://tumblr.com/tagged/wiiu] "#gaming":[https://tumblr.com/tagged/gaming] "#gif":[https://tumblr.com/tagged/gif] "#animated gif":[https://tumblr.com/tagged/animated%20gif] "#saltspray rig":[https://tumblr.com/tagged/saltspray%20rig] "#ink":[https://tumblr.com/tagged/ink] "#i'm a kid now":[https://tumblr.com/tagged/i'm%20a%20kid%20now] "#i'm a squid now":[https://tumblr.com/tagged/i'm%20a%20squid%20now] "#squid":[https://tumblr.com/tagged/squid]
        EOS
      )
    end

    context "A *.media.tumblr.com/$hash/tumblr_inline_$id_$size.gif URL with a larger size" do
      strategy_should_work(
        "https://68.media.tumblr.com/ee02048f5578595badc95905e17154b4/tumblr_inline_ofbr4452601sk4jd9_250.gif",
        image_urls: %w[https://media.tumblr.com/ee02048f5578595badc95905e17154b4/tumblr_inline_ofbr4452601sk4jd9_1280.gif],
        media_files: [{ file_size: 110_348 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A *.media.tumblr.com/tumblr_$id_$size.jpg URL without a larger size" do
      strategy_should_work(
        "https://25.media.tumblr.com/tumblr_lxbzel2H5y1r9yjhso1_500.jpg",
        image_urls: %w[https://media.tumblr.com/tumblr_lxbzel2H5y1r9yjhso1_1280.jpg],
        media_files: [{ file_size: 41_803 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A *.media.tumblr.com/tumblr_$id_$size.jpg URL with a larger size" do
      strategy_should_work(
        "http://media.tumblr.com/tumblr_m24kbxqKAX1rszquso1_250.jpg",
        image_urls: %w[https://media.tumblr.com/tumblr_m24kbxqKAX1rszquso1_1280.jpg],
        media_files: [{ file_size: 101_869 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A *.media.tumblr.com/tumblr_$id_$size.png URL with a larger size" do
      strategy_should_work(
        "https://25.media.tumblr.com/tumblr_m2dxb8aOJi1rop2v0o1_500.png",
        image_urls: %w[https://media.tumblr.com/tumblr_m2dxb8aOJi1rop2v0o1_1280.png],
        media_files: [{ file_size: 64_176 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A *.media.tumblr.com/tumblr_$id_$size.pnj URL" do
      strategy_should_work(
        "https://media.tumblr.com/701a535af224f89684d2cfcc097575ef/tumblr_pjsx70RakC1y0gqjko1_1280.pnj",
        image_urls: %w[https://media.tumblr.com/701a535af224f89684d2cfcc097575ef/tumblr_pjsx70RakC1y0gqjko1_1280.png],
        media_files: [{ file_size: 291_074, file_ext: :jpg }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A *.media.tumblr.com/$key/$size/$hash.jpg URL" do
      strategy_should_work(
        "https://64.media.tumblr.com/3dfdab77d913ad1ea59f22407d6ac6f3/b1764aa0f9c378d0-23/s1280x1920/46f4af7ec94456f8fef380ee6311eb81178ce7e9.jpg",
        image_urls: %w[https://64.media.tumblr.com/3dfdab77d913ad1ea59f22407d6ac6f3/b1764aa0f9c378d0-23/s21000x21000/402eb21f2ae48d0d3822cb2cb943eb247e735f2f.jpg],
        media_files: [{ file_size: 6_724_025 }],
        page_url: "https://make-do5.tumblr.com/post/619663949657423872",
        profile_url: "https://make-do5.tumblr.com",
        profile_urls: %w[https://make-do5.tumblr.com https://www.tumblr.com/blog/view/t:mfLnbjMXZg93S_W11dlP5w],
        display_name: nil,
        username: "make-do5",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["original", "https://tumblr.com/tagged/original"],
          ["illustration", "https://tumblr.com/tagged/illustration"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "#original":[https://tumblr.com/tagged/original] "#illustration":[https://tumblr.com/tagged/illustration]
        EOS
      )
    end

    context "A *.media.tumblr.com/$key/$size/$hash.pnj URL" do
      strategy_should_work(
        "https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s540x810/6433414944c280dfd6e8bb482e1d9f6466433901.pnj",
        image_urls: %w[https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s21000x21000/05f92acb893af4b0f738f1518b49d624038c9c5e.png],
        media_files: [{ file_size: 326_871 }],
        page_url: "https://esper-eclipse.tumblr.com/post/686575447718395904",
        profile_url: "https://esper-eclipse.tumblr.com",
        profile_urls: %w[https://esper-eclipse.tumblr.com https://www.tumblr.com/blog/view/t:cmKtU69WgOIxnNlff3kjaw],
        display_name: nil,
        username: "esper-eclipse",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["diddle", "https://tumblr.com/tagged/diddle"],
          ["audibly laughed i think i will start calling doodles diddles", "https://tumblr.com/tagged/audibly%20laughed%20i%20think%20i%20will%20start%20calling%20doodles%20diddles"],
          ["mob psycho 100", "https://tumblr.com/tagged/mob%20psycho%20100"],
          ["mp100", "https://tumblr.com/tagged/mp100"],
          ["hanazawa teruki", "https://tumblr.com/tagged/hanazawa%20teruki"],
          ["espclpse", "https://tumblr.com/tagged/espclpse"],
          ["i love rendering teru so much", "https://tumblr.com/tagged/i%20love%20rendering%20teru%20so%20much"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Teru doddle

          "#diddle":[https://tumblr.com/tagged/diddle] "#audibly laughed i think i will start calling doodles diddles":[https://tumblr.com/tagged/audibly%20laughed%20i%20think%20i%20will%20start%20calling%20doodles%20diddles] "#mob psycho 100":[https://tumblr.com/tagged/mob%20psycho%20100] "#mp100":[https://tumblr.com/tagged/mp100] "#hanazawa teruki":[https://tumblr.com/tagged/hanazawa%20teruki] "#espclpse":[https://tumblr.com/tagged/espclpse] "#i love rendering teru so much":[https://tumblr.com/tagged/i%20love%20rendering%20teru%20so%20much]
        EOS
      )
    end

    context "A va.media.tumblr.com/tumblr_$id.mp4 URL" do
      strategy_should_work(
        "https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl.mp4",
        image_urls: %w[https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl.mp4],
        media_files: [{ file_size: 7_960_082 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A vtt.tumblr.com/tumblr_$id_$size.mp4 URL" do
      strategy_should_work(
        "https://vtt.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4",
        image_urls: %w[https://vtt.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4],
        media_files: [{ file_size: 7_960_082 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A static.tumblr.com URL" do
      strategy_should_work(
        "https://static.tumblr.com/923d3a1b85bdabcb6276ea921911497f/w3ze2u2/mdHpc3im5/tumblr_static_cd6gq50ia8oc8s04kcok44gkc.jpg",
        image_urls: %w[https://static.tumblr.com/923d3a1b85bdabcb6276ea921911497f/w3ze2u2/mdHpc3im5/tumblr_static_cd6gq50ia8oc8s04kcok44gkc.jpg],
        media_files: [{ file_size: 1_711_890 }],
        page_url: nil,
        display_name: nil,
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A photo post with a single image" do
      strategy_should_work(
        "https://noizave.tumblr.com/post/162206271767",
        image_urls: %w[https://media.tumblr.com/3bbfcbf075ddf969c996641b264086fd/tumblr_os2buiIOt51wsfqepo1_1280.png],
        media_files: [{ file_size: 3_652 }],
        page_url: "https://noizave.tumblr.com/post/162206271767",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: Time.parse("2017-06-24T17:42:18.000000Z"),
        updated_at: nil,
        tags: [
          ["tag", "https://tumblr.com/tagged/tag"],
          ["red hair", "https://tumblr.com/tagged/red%20hair"],
          ["red-hair", "https://tumblr.com/tagged/red-hair"],
          ["red_hair", "https://tumblr.com/tagged/red_hair"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          h2. header

          [hr]

          plain [b]bold[/b] [i]italics[/i] [s]strike[/s]

          1. one
          2. two

          * one

          ** two

          [quote]
          quote
          [/quote]

          "link":[http://www.google.com]

          "#tag":[https://tumblr.com/tagged/tag] "#red hair":[https://tumblr.com/tagged/red%20hair] "#red-hair":[https://tumblr.com/tagged/red-hair] "#red_hair":[https://tumblr.com/tagged/red_hair]
        EOS
      )
    end

    context "A text post with inline images" do
      strategy_should_work(
        "https://noizave.tumblr.com/post/162221502947",
        image_urls: %w[
          https://media.tumblr.com/afed9f5b3c33c39dc8c967e262955de2/tumblr_inline_os2zhkfhY01v11u29_1280.png
          https://media.tumblr.com/7c4d2c6843466f92c3dd0516e749ec35/tumblr_inline_os2zkg02xH1v11u29_1280.jpg
        ],
        media_files: [
          { file_size: 7_603 },
          { file_size: 10_129 },
        ],
        page_url: "https://noizave.tumblr.com/post/162221502947",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: Time.parse("2017-06-25T02:14:44.000000Z"),
        updated_at: nil,
        tags: [
          ["tag1 tag2", "https://tumblr.com/tagged/tag1%20tag2"],
        ],
        dtext_artist_commentary_title: "test post",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          description

          "#tag1 tag2":[https://tumblr.com/tagged/tag1%20tag2]
        EOS
      )
    end

    context "A video post with inline images" do
      strategy_should_work(
        "https://noizave.tumblr.com/post/162222617101",
        image_urls: %w[
          https://va.media.tumblr.com/tumblr_os31dkexhK1wsfqep.mp4
          https://media.tumblr.com/afed9f5b3c33c39dc8c967e262955de2/tumblr_inline_os31dclyCR1v11u29_1280.png
        ],
        media_files: [
          { file_size: 59_990 },
          { file_size: 7_603 },
        ],
        page_url: "https://noizave.tumblr.com/post/162222617101",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: Time.parse("2017-06-25T02:53:47.000000Z"),
        updated_at: nil,
        tags: [
          ["tag1", "https://tumblr.com/tagged/tag1"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          description

          "#tag1":[https://tumblr.com/tagged/tag1]
        EOS
      )
    end

    context "A video post" do
      strategy_should_work(
        "https://cloudstation.tumblr.com/post/697975577362251776/direct-quote-from-kaiba-post-battle-city",
        image_urls: %w[https://va.media.tumblr.com/tumblr_rjoh0hR8Xe1teimlz_720.mp4],
        media_files: [{ file_size: 1_073_148 }],
        page_url: "https://cloudstation.tumblr.com/post/697975577362251776",
        profile_url: "https://cloudstation.tumblr.com",
        profile_urls: %w[https://cloudstation.tumblr.com https://www.tumblr.com/blog/view/t:mjWQSYEXzLzJLcA1Q5IP6w],
        display_name: nil,
        username: "cloudstation",
        published_at: Time.parse("2022-10-13T06:09:41.000000Z"),
        updated_at: nil,
        tags: [
          ["I heard this audio and ran to make this", "https://tumblr.com/tagged/I%20heard%20this%20audio%20and%20ran%20to%20make%20this"],
          ["seto kaiba", "https://tumblr.com/tagged/seto%20kaiba"],
          ["jounouchi katsuya", "https://tumblr.com/tagged/jounouchi%20katsuya"],
          ["yami yugi", "https://tumblr.com/tagged/yami%20yugi"],
          ["ygo", "https://tumblr.com/tagged/ygo"],
          ["video", "https://tumblr.com/tagged/video"],
          ["my art", "https://tumblr.com/tagged/my%20art"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          direct quote from kaiba post battle city tournament

          "#I heard this audio and ran to make this":[https://tumblr.com/tagged/I%20heard%20this%20audio%20and%20ran%20to%20make%20this] "#seto kaiba":[https://tumblr.com/tagged/seto%20kaiba] "#jounouchi katsuya":[https://tumblr.com/tagged/jounouchi%20katsuya] "#yami yugi":[https://tumblr.com/tagged/yami%20yugi] "#ygo":[https://tumblr.com/tagged/ygo] "#video":[https://tumblr.com/tagged/video] "#my art":[https://tumblr.com/tagged/my%20art]
        EOS
      )
    end

    context "A video post with an embedded Youtube video" do
      strategy_should_work(
        "https://ebith1969.tumblr.com/post/48214164804",
        image_urls: [],
        page_url: "https://ebith1969.tumblr.com/post/48214164804",
        profile_url: "https://ebith1969.tumblr.com",
        profile_urls: %w[https://ebith1969.tumblr.com https://www.tumblr.com/blog/view/t:ndoUOsFsn0g70eGr4iDEhg],
        display_name: nil,
        username: "ebith1969",
        published_at: Time.parse("2013-04-17T19:00:34.000000Z"),
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "2009.03.05",
      )
    end

    context "A text post with an inline video" do
      strategy_should_work(
        "https://www.tumblr.com/yraa/736364675654123520/the-divorce-is-going-well-original",
        image_urls: %w[https://va.media.tumblr.com/tumblr_s5g5gyT1oY1rnax4f_720.mp4],
        media_files: [{ file_size: 11_506_357 }],
        page_url: "https://yraa.tumblr.com/post/736364675654123520",
        profile_url: "https://yraa.tumblr.com",
        profile_urls: %w[https://yraa.tumblr.com https://www.tumblr.com/blog/view/t:uztwIfGSTcBJw5KGNQNV1A],
        display_name: nil,
        username: "yraa",
        published_at: Time.parse("2023-12-10T23:47:58.000000Z"),
        updated_at: nil,
        tags: [
          ["or maybe it is just... going", "https://tumblr.com/tagged/or%20maybe%20it%20is%20just...%20going"],
          ["genshin impact", "https://tumblr.com/tagged/genshin%20impact"],
          ["haikaveh", "https://tumblr.com/tagged/haikaveh"],
          ["bad animatic", "https://tumblr.com/tagged/bad%20animatic"],
          ["i'm sorry", "https://tumblr.com/tagged/i'm%20sorry"],
          ["was imagining this for a while and then procreate released their animation app and i had to", "https://tumblr.com/tagged/was%20imagining%20this%20for%20a%20while%20and%20then%20procreate%20released%20their%20animation%20app%20and%20i%20had%20to"],
          ["today yra desperately tries to figure out procreate dreams. tomorrow?? who knows", "https://tumblr.com/tagged/today%20yra%20desperately%20tries%20to%20figure%20out%20procreate%20dreams.%20tomorrow%3F%3F%20who%20knows"],
          ["crawls back into cave", "https://tumblr.com/tagged/crawls%20back%20into%20cave"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          the divorce is going well

          (edit: added subs) ("original":[https://youtu.be/6youGMi8m-Y?si=XX6Z-KNPOS6BIdr3])

          "#or maybe it is just... going":[https://tumblr.com/tagged/or%20maybe%20it%20is%20just...%20going] "#genshin impact":[https://tumblr.com/tagged/genshin%20impact] "#haikaveh":[https://tumblr.com/tagged/haikaveh] "#bad animatic":[https://tumblr.com/tagged/bad%20animatic] "#i'm sorry":[https://tumblr.com/tagged/i'm%20sorry] "#was imagining this for a while and then procreate released their animation app and i had to":[https://tumblr.com/tagged/was%20imagining%20this%20for%20a%20while%20and%20then%20procreate%20released%20their%20animation%20app%20and%20i%20had%20to] "#today yra desperately tries to figure out procreate dreams. tomorrow?? who knows":[https://tumblr.com/tagged/today%20yra%20desperately%20tries%20to%20figure%20out%20procreate%20dreams.%20tomorrow%3F%3F%20who%20knows] "#crawls back into cave":[https://tumblr.com/tagged/crawls%20back%20into%20cave]
        EOS
      )
    end

    context "An answer post with inline images" do
      strategy_should_work(
        "https://noizave.tumblr.com/post/171237880542/test-ask",
        image_urls: %w[https://media.tumblr.com/cb481f031010e8ddad564b2150149c9a/tumblr_inline_p4nxoyLrSh1v11u29_1280.png],
        media_files: [{ file_size: 724 }],
        page_url: "https://noizave.tumblr.com/post/171237880542",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: Time.parse("2018-02-24T16:27:08.000000Z"),
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          Anonymous asked:

          test ask
          [/quote]

          test answer
        EOS
      )
    end

    context "A tumblr.com/$blog_name/$work_id URL" do
      strategy_should_work(
        "https://tumblr.com/munespice/683613396085719040",
        image_urls: %w[https://64.media.tumblr.com/fd6b4692f6e902af861fbc242736ae61/010fd31ffbc70e84-a8/s21000x21000/e0587516e05bae4cec244921f220b45bed08335c.jpg],
        media_files: [{ file_size: 349_820 }],
        page_url: "https://munespice.tumblr.com/post/683613396085719040",
        profile_url: "https://munespice.tumblr.com",
        profile_urls: %w[https://munespice.tumblr.com https://www.tumblr.com/blog/view/t:49Dp_RHWG5GIJtWlR4BFFQ],
        display_name: nil,
        username: "munespice",
        published_at: Time.parse("2022-05-07T17:28:58.000000Z"),
        updated_at: nil,
        tags: [
          ["bulbasaur", "https://tumblr.com/tagged/bulbasaur"],
          ["munespice", "https://tumblr.com/tagged/munespice"],
          ["munespice art", "https://tumblr.com/tagged/munespice%20art"],
          ["cute art", "https://tumblr.com/tagged/cute%20art"],
          ["digital illustration", "https://tumblr.com/tagged/digital%20illustration"],
          ["pokemon", "https://tumblr.com/tagged/pokemon"],
          ["art", "https://tumblr.com/tagged/art"],
          ["artists on tumblr", "https://tumblr.com/tagged/artists%20on%20tumblr"],
          ["pokemon fanart", "https://tumblr.com/tagged/pokemon%20fanart"],
          ["chibifanart", "https://tumblr.com/tagged/chibifanart"],
          ["pokemon art", "https://tumblr.com/tagged/pokemon%20art"],
          ["plantlover", "https://tumblr.com/tagged/plantlover"],
          ["ivysaur", "https://tumblr.com/tagged/ivysaur"],
          ["venusaur", "https://tumblr.com/tagged/venusaur"],
          ["grass pokemon", "https://tumblr.com/tagged/grass%20pokemon"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          ‘saur family 🌱

          "#bulbasaur":[https://tumblr.com/tagged/bulbasaur] "#munespice":[https://tumblr.com/tagged/munespice] "#munespice art":[https://tumblr.com/tagged/munespice%20art] "#cute art":[https://tumblr.com/tagged/cute%20art] "#digital illustration":[https://tumblr.com/tagged/digital%20illustration] "#pokemon":[https://tumblr.com/tagged/pokemon] "#art":[https://tumblr.com/tagged/art] "#artists on tumblr":[https://tumblr.com/tagged/artists%20on%20tumblr] "#pokemon fanart":[https://tumblr.com/tagged/pokemon%20fanart] "#chibifanart":[https://tumblr.com/tagged/chibifanart] "#pokemon art":[https://tumblr.com/tagged/pokemon%20art] "#plantlover":[https://tumblr.com/tagged/plantlover] "#ivysaur":[https://tumblr.com/tagged/ivysaur] "#venusaur":[https://tumblr.com/tagged/venusaur] "#grass pokemon":[https://tumblr.com/tagged/grass%20pokemon]
        EOS
      )
    end

    context "A tumblr.com/dashboard/blog/$blog_name/$work_id URL" do
      strategy_should_work(
        "https://www.tumblr.com/dashboard/blog/noizave/162206271767",
        image_urls: %w[https://media.tumblr.com/3bbfcbf075ddf969c996641b264086fd/tumblr_os2buiIOt51wsfqepo1_1280.png],
        media_files: [{ file_size: 3_652 }],
        page_url: "https://noizave.tumblr.com/post/162206271767",
        profile_url: "https://noizave.tumblr.com",
        profile_urls: %w[https://noizave.tumblr.com https://www.tumblr.com/blog/view/t:-NWtxLPYlvb8uKCgZEI3WA],
        display_name: nil,
        username: "noizave",
        published_at: Time.parse("2017-06-24T17:42:18.000000Z"),
        updated_at: nil,
        tags: [
          ["tag", "https://tumblr.com/tagged/tag"],
          ["red hair", "https://tumblr.com/tagged/red%20hair"],
          ["red-hair", "https://tumblr.com/tagged/red-hair"],
          ["red_hair", "https://tumblr.com/tagged/red_hair"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          h2. header

          [hr]

          plain [b]bold[/b] [i]italics[/i] [s]strike[/s]

          1. one
          2. two

          * one

          ** two

          [quote]
          quote
          [/quote]

          "link":[http://www.google.com]

          "#tag":[https://tumblr.com/tagged/tag] "#red hair":[https://tumblr.com/tagged/red%20hair] "#red-hair":[https://tumblr.com/tagged/red-hair] "#red_hair":[https://tumblr.com/tagged/red_hair]
        EOS
      )
    end

    context "An image url from a regular Tumblr post" do
      strategy_should_work(
        "https://64.media.tumblr.com/591b370b9deb7c6ef33d8c18dc2c8db5/tumblr_ph5huubDdz1w0f6yio1_1280.jpg",
        image_urls: %w[https://media.tumblr.com/591b370b9deb7c6ef33d8c18dc2c8db5/tumblr_ph5huubDdz1w0f6yio1_1280.jpg],
        media_files: [{ file_size: 332_709 }],
        page_url: "https://compllege.tumblr.com/post/179415753146",
        profile_url: "https://compllege.tumblr.com",
        profile_urls: %w[https://compllege.tumblr.com https://www.tumblr.com/blog/view/t:qaph3Ovl5GDlN4ReON15rg],
        display_name: nil,
        username: "compllege",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          CODL-0001 “C-Experiment”

          2018年10月28日 M3
          第一展示場 I-05ab “compllege” & “wavforme” にて
          ダウンロードカードを頒布予定
          後日DL版も販売予定
          ￥500

          ※wavformeと合同会計です。

          Track List

          01. Opening

          02. Encounter (feat. Nhato)

          03. Human relations (feat. MK)

          04. The Angels

          05. A Moment of Silence (feat. Tomohiko Togashi)

          KORG Gadget for Nintendo Switchを使用し、楽曲を制作しました。

          今回はゲストにNhato氏、MK氏、Tomohiko Togashi氏を招いて共作しております。

          今回はCDではなく、ダウンロードカードの頒布となります。

          デザインは"LiGHTEN":[https://twitter.com/LiGHTEN]、ジャケットイラストは"東山エイト":[http://08b.tokyo]が担当しています。

          今回は折角なので、制作している風景を撮影し、動画をYoutubeにアップロードいたしました。

          <https://www.youtube.com/embed/qHC92e92jac>

          第1段はNhato氏との共作です。是非ご覧ください。

          <https://w.soundcloud.com/player/?url=https%3A//api.soundcloud.com/tracks/520739574&color=%23ff5500&auto_play=false&hide_related=false&show_comments=true&show_user=true&show_reposts=false&show_teaser=true&visual=true>
        EOS
      )
    end

    context "An image url from a custom blog domain" do
      strategy_should_work(
        "https://64.media.tumblr.com/68e6c4db6bac37cf9d6a166c133cf758/b81004325e350a36-c3/s1280x1920/a23c96c128b296219ff41a0178fe3e53f05e6680.png",
        image_urls: %w[https://64.media.tumblr.com/68e6c4db6bac37cf9d6a166c133cf758/b81004325e350a36-c3/s21000x21000/4d7ef161fe11d1395fd86890a3680b6313352d63.png],
        media_files: [{ file_size: 216_049 }],
        page_url: "https://yraa.tumblr.com/post/188271069189",
        profile_url: "https://yraa.tumblr.com",
        profile_urls: %w[https://yraa.tumblr.com https://www.tumblr.com/blog/view/t:uztwIfGSTcBJw5KGNQNV1A],
        display_name: nil,
        username: "yraa",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["ffxiv", "https://tumblr.com/tagged/ffxiv"],
          ["draw", "https://tumblr.com/tagged/draw"],
          ["i'm a cat i'm a kitty cat and i dance dance dance", "https://tumblr.com/tagged/i'm%20a%20cat%20i'm%20a%20kitty%20cat%20and%20i%20dance%20dance%20dance"],
          ["is anyone still even here", "https://tumblr.com/tagged/is%20anyone%20still%20even%20here"],
          ["crawls back into damp cave", "https://tumblr.com/tagged/crawls%20back%20into%20damp%20cave"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "@phantom-miria":[https://www.tumblr.com/phantom-miria]

          "#ffxiv":[https://tumblr.com/tagged/ffxiv] "#draw":[https://tumblr.com/tagged/draw] "#i'm a cat i'm a kitty cat and i dance dance dance":[https://tumblr.com/tagged/i'm%20a%20cat%20i'm%20a%20kitty%20cat%20and%20i%20dance%20dance%20dance] "#is anyone still even here":[https://tumblr.com/tagged/is%20anyone%20still%20even%20here] "#crawls back into damp cave":[https://tumblr.com/tagged/crawls%20back%20into%20damp%20cave]
        EOS
      )
    end

    context "A post from a custom blog domain (1)" do
      strategy_should_work(
        "https://yra.sixc.me/post/188271069189",
        options: { fetch_unknown_sites: true },
        image_urls: %w[https://64.media.tumblr.com/68e6c4db6bac37cf9d6a166c133cf758/b81004325e350a36-c3/s21000x21000/4d7ef161fe11d1395fd86890a3680b6313352d63.png],
        media_files: [{ file_size: 216_049 }],
        page_url: "https://yraa.tumblr.com/post/188271069189",
        profile_url: "https://yraa.tumblr.com",
        profile_urls: %w[https://yraa.tumblr.com https://www.tumblr.com/blog/view/t:uztwIfGSTcBJw5KGNQNV1A],
        display_name: nil,
        username: "yraa",
        published_at: Time.parse("2019-10-11T04:21:14.000000Z"),
        updated_at: nil,
        tags: [
          ["ffxiv", "https://tumblr.com/tagged/ffxiv"],
          ["draw", "https://tumblr.com/tagged/draw"],
          ["i'm a cat i'm a kitty cat and i dance dance dance", "https://tumblr.com/tagged/i'm%20a%20cat%20i'm%20a%20kitty%20cat%20and%20i%20dance%20dance%20dance"],
          ["is anyone still even here", "https://tumblr.com/tagged/is%20anyone%20still%20even%20here"],
          ["crawls back into damp cave", "https://tumblr.com/tagged/crawls%20back%20into%20damp%20cave"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "@phantom-miria":[https://www.tumblr.com/phantom-miria]

          "#ffxiv":[https://tumblr.com/tagged/ffxiv] "#draw":[https://tumblr.com/tagged/draw] "#i'm a cat i'm a kitty cat and i dance dance dance":[https://tumblr.com/tagged/i'm%20a%20cat%20i'm%20a%20kitty%20cat%20and%20i%20dance%20dance%20dance] "#is anyone still even here":[https://tumblr.com/tagged/is%20anyone%20still%20even%20here] "#crawls back into damp cave":[https://tumblr.com/tagged/crawls%20back%20into%20damp%20cave]
        EOS
      )
    end

    context "A post from a custom blog domain (2)" do
      setup do
        skip "Dead domain"
      end

      strategy_should_work(
        "https://d-floe.art/post/190738927749/commission-of-kat-from-gravity-rush",
        options: { fetch_unknown_sites: true },
        image_urls: %w[https://64.media.tumblr.com/faab3d1d9537b9e4e3fe8f04487a1210/42ecfb675692be33-70/s21000x21000/16b1914c6c4834363f30782eebbe045a3721de3b.png],
        media_files: [{ file_size: 470_221 }],
        page_url: "https://d-floe.tumblr.com/post/190738927749",
        profile_url: "https://d-floe.tumblr.com",
        profile_urls: %w[https://d-floe.tumblr.com],
        display_name: nil,
        username: "d-floe",
        updated_at: nil,
        tags: [
          ["2x2F3", "https://tumblr.com/tagged/2x2F3"],
          ["d-floe", "https://tumblr.com/tagged/d-floe"],
          ["Illustration", "https://tumblr.com/tagged/Illustration"],
          ["gravity rush", "https://tumblr.com/tagged/gravity%20rush"],
          ["kat", "https://tumblr.com/tagged/kat"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Commission of Kat from Gravity Rush

          "#2x2F3":[https://tumblr.com/tagged/2x2F3] "#d-floe":[https://tumblr.com/tagged/d-floe] "#Illustration":[https://tumblr.com/tagged/Illustration] "#gravity rush":[https://tumblr.com/tagged/gravity%20rush] "#kat":[https://tumblr.com/tagged/kat]
        EOS
      )
    end

    context "A tmblr.co post URL" do
      strategy_should_work(
        "https://tmblr.co/ZdPV4t2OHwdv5",
        image_urls: %w[https://media.tumblr.com/605632aa2d218410edaa2f9e2f3a1646/tumblr_ots53vjhn61s5nooco1_1280.png],
        media_files: [{ file_size: 466_730 }],
        page_url: "https://techsupportdog.tumblr.com/post/163509337669",
        profile_url: "https://techsupportdog.tumblr.com",
        profile_urls: %w[https://techsupportdog.tumblr.com https://www.tumblr.com/blog/view/t:jjqr0ixl1eRiqW61tMZ9Sg],
        display_name: nil,
        username: "techsupportdog",
        published_at: Time.parse("2017-07-28T02:47:55.000000Z"),
        updated_at: nil,
        tags: [
          ["anime girl", "https://tumblr.com/tagged/anime%20girl"],
          ["anime art", "https://tumblr.com/tagged/anime%20art"],
          ["spiderman", "https://tumblr.com/tagged/spiderman"],
          ["superior spider-man", "https://tumblr.com/tagged/superior%20spider-man"],
          ["Binkan", "https://tumblr.com/tagged/Binkan"],
          ["shimoneta", "https://tumblr.com/tagged/shimoneta"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "#anime girl":[https://tumblr.com/tagged/anime%20girl] "#anime art":[https://tumblr.com/tagged/anime%20art] "#spiderman":[https://tumblr.com/tagged/spiderman] "#superior spider-man":[https://tumblr.com/tagged/superior%20spider-man] "#Binkan":[https://tumblr.com/tagged/Binkan] "#shimoneta":[https://tumblr.com/tagged/shimoneta]
        EOS
      )
    end

    context "A reblogged post" do
      strategy_should_work(
        "https://www.tumblr.com/lizalfosrise/731136514455666688/can-you-draw-shiki-from-senran-kagura",
        image_urls: [],
        page_url: "https://lizalfosrise.tumblr.com/post/731136514455666688",
        profile_url: "https://lizalfosrise.tumblr.com",
        profile_urls: %w[https://lizalfosrise.tumblr.com https://www.tumblr.com/blog/view/t:ECdB8dg1DcscOTXTV6mYEQ],
        display_name: nil,
        username: "lizalfosrise",
        published_at: Time.parse("2023-10-14T06:48:35.000000Z"),
        updated_at: nil,
        tags: [
          ["adorable", "https://tumblr.com/tagged/adorable"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          Anonymous asked:

          Can you draw Shiki from Senran Kagura?
          [/quote]

          [quote]
          "pencilanon":[https://pencilanon.tumblr.com/post/172837943488] answered:

          "[image]":[https://64.media.tumblr.com/a4269a8e3442a025223561525fac778e/tumblr_inline_p71hzjtrPh1u6mv10_540.png]

          Sure

          *EDIT full version [b]"here":[https://files.catbox.moe/fxhzs4.png][/b]
          [/quote]

          "#adorable":[https://tumblr.com/tagged/adorable]
        EOS
      )
    end

    context "A commentary with alt text containing multiple paragraphs" do
      strategy_should_work(
        "https://dee-toraburu.tumblr.com/post/697041312401309696/fanart-of-alphonse-made-for-the-ee-anthology",
        image_urls: %w[https://64.media.tumblr.com/29f28e784f0c37b28546dddfab759b66/683448bbce5cf754-41/s21000x21000/febb7581082b418f8ced5fa5f3d65eb7d1773680.jpg],
        media_files: [{ file_size: 350_886 }],
        page_url: "https://dee-toraburu.tumblr.com/post/697041312401309696",
        profile_url: "https://dee-toraburu.tumblr.com",
        profile_urls: %w[https://dee-toraburu.tumblr.com https://www.tumblr.com/blog/view/t:D-IDgNoiVo_TVSh4fnmW9g],
        display_name: nil,
        username: "dee-toraburu",
        published_at: Time.parse("2022-10-02T22:39:57.000000Z"),
        updated_at: nil,
        tags: [
          ["fullmetal alchemist", "https://tumblr.com/tagged/fullmetal%20alchemist"],
          ["fullmetal alchemist brotherhood", "https://tumblr.com/tagged/fullmetal%20alchemist%20brotherhood"],
          ["alphonse elric", "https://tumblr.com/tagged/alphonse%20elric"],
          ["fma:b", "https://tumblr.com/tagged/fma:b"],
          ["fma", "https://tumblr.com/tagged/fma"],
          ["my art", "https://tumblr.com/tagged/my%20art"],
          ["fanart", "https://tumblr.com/tagged/fanart"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          h6. Image description

          A digital illustration of a bust of Al in his human body. The highly symbolic illustration style is reminiscent of Art Nouveau from the Belle Epoque. It uses flat colors and bold, round lines.

          In the center of the image, Al is shown in profile, completely facing the left side of the image. The bust cuts off at Al’s neck. Al’s long hair, in various shades of gold, falls in front of his face on the side not facing the viewer and falls in whirling curls down towards the bottom left corner of the image. On the visible side of Al’s face, his hair is tucked behind his left ear, extending in a swoop behind him and out of the frame of the image. Two strands fall loosely over his left cheek. Looking vaguely melancholic and pensive, Al’s visible golden eye is wide open, with stylistically thick eyelashes. His mouth is slightly parted and his eyebrows barely raised.

          Behind Al’s neck, a deep red arc highlights the edge of his bust, reminiscent of blood. Its bottom edge is broken up, like it is fraying or dripping. Delicate wrought iron fences run across the middle of the illustration behind Al, starting at neck level on the left and stepping up to eye level on the right. On the left, there are purple flowers and bright green leaves behind the fence, but on the right, the same flowers in a paler purple reach through the fence to curl around the back of Al’s head.

          Slightly above Al on the left border of the image is a stylized sun in dark gold. Text underneath it reads “Anima” - the Latin for ‘soul’ - in all caps. A matching moon is on the right, with text that reads “Spiritus” - Latin for ‘spirit’ - in all caps beneath it.

          Between them at the very top of the image, a combined sun and moon is drawn in dark gold and black. It is bordered by two curving black arms extending toward it from either side, like the arms that reach out from The Gate of Truth. Behind the arms and combined sun and moon, a horizontal rectangle of orange sunset, surrounded by a gold border.

          The bottom of the combined sun and moon is dark with blood, blood dripping off of its rays. Between the bottom of the sun-moon symbol and the top of Al’s head sits a small philosopher’s stone. The top of Al’s head is cast in a reddish light, either from the sunset or the stone.

          Small shards of philosopher’s stone are strewn across the top half of the image. The sun and moon combination has dripped blood across flowers behind the fence near Al and the flowers around his head.

          At the very bottom of the image on the right, there is text that reads “Fullmetal Alchemist” in a curvy Art Nouveau font. The “T” in Fullmetal is replaced by a Flamel symbol, like Ed wears on the back of his red coat. The text is underlined with a thick, curving black border, a dark green vine, and an array of golden gears in the right hand corner.
          [/quote]

          [b]B[/b][b]o[/b][b]d[/b][b]y[/b][b],[/b][b]M[/b][b]i[/b][b]n[/b][b]d[/b][b]&[/b][b]S[/b][b]o[/b][b]u[/b][b]l[/b]

          [tn]Fanart of Alphonse, made for the E.E. Anthology – "@equivalentexchangeanthology":[https://www.tumblr.com/equivalentexchangeanthology] ⚕️[/tn]
          [tn]▪︎ "Image description (audio available)":[https://href.li?https://ee-anthology.dreamwidth.org/tag/artist:+dee+trowble][/tn]

          "#fullmetal alchemist":[https://tumblr.com/tagged/fullmetal%20alchemist] "#fullmetal alchemist brotherhood":[https://tumblr.com/tagged/fullmetal%20alchemist%20brotherhood] "#alphonse elric":[https://tumblr.com/tagged/alphonse%20elric] "#fma:b":[https://tumblr.com/tagged/fma:b] "#fma":[https://tumblr.com/tagged/fma] "#my art":[https://tumblr.com/tagged/my%20art] "#fanart":[https://tumblr.com/tagged/fanart]
        EOS
      )
    end

    context "A commentary with mulitple images with alt text" do
      strategy_should_work(
        "https://timestables.tumblr.com/post/672495082090430464",
        image_urls: %w[
          https://64.media.tumblr.com/05c6636c72a93a59f3e480e4c8fb0933/862b6ac896d7b4d7-10/s21000x21000/5e35c58a2f70c34eefefaadb7f7f5265e90dfc4f.png
          https://64.media.tumblr.com/99cc150f9604305c040b3c2729b2aabf/862b6ac896d7b4d7-a0/s21000x21000/be90b779ece79d49d5c1360bafa51c104e3439f0.png
          https://64.media.tumblr.com/828e84cc37a0f3ec64190ca6d1bd9e57/862b6ac896d7b4d7-77/s21000x21000/e579296c67dcf4bc718c274a9c634de208a65167.png
          https://64.media.tumblr.com/eb8a0a4150334a3df969bab389b7ba64/862b6ac896d7b4d7-1d/s21000x21000/a82cdcd150ded8b37f4b013eac91004d617f66a9.png
        ],
        media_files: [
          { file_size: 1_061_912 },
          { file_size: 595_646 },
          { file_size: 646_992 },
          { file_size: 523_602 },
        ],
        page_url: "https://timestables.tumblr.com/post/672495082090430464",
        profile_url: "https://timestables.tumblr.com",
        profile_urls: %w[https://timestables.tumblr.com https://www.tumblr.com/blog/view/t:4KxzyV-5bH7nO52C4LeebQ],
        display_name: nil,
        username: "timestables",
        published_at: Time.parse("2022-01-05T00:08:07.000000Z"),
        updated_at: nil,
        tags: [
          ["orv", "https://tumblr.com/tagged/orv"],
          ["myart", "https://tumblr.com/tagged/myart"],
          ["ok back 2 school", "https://tumblr.com/tagged/ok%20back%202%20school"],
          ["tentatively... i still have to get to the hsy part of the reread so i can draw hsy💜", "https://tumblr.com/tagged/tentatively...%20i%20still%20have%20to%20get%20to%20the%20hsy%20part%20of%20the%20reread%20so%20i%20can%20draw%20hsy💜"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          h6. Image description

          page of Kim Dokja drawings from omniscient readers viewpoint. One of him looking at the ground like an investigator, one as demon king of salvation looking gentle with biyoo. and one of him with a very smug expression as he is held by the scruff by (implied) yoo joonghyuk
          [/quote]

          [quote]
          h6. Image description

          drawing of kdj and yjh. They are sitting next to eachother facing away. yjh is calm with his eyes closed, a thought bubble is shown above his head showing a crude drawing of him murdering kdj. kdj is looking up at the thought bubble with a nervous discomfort.
          [/quote]

          [quote]
          h6. Image description

          small comic of han sooyoung wearing a white jacket, a text bubble reads "Kim Dokja read my mind right now". she then looks up with confrontational expression. the text bubble reads in large letters "[Bitch]"
          [/quote]

          [quote]
          h6. Image description

          drawings of Kim Dokja from omniscient readers viewpoint. He is smiling and the text reads "heres where i would brag about my cool best friend yoo joonghyuk to the three ways to survive a ruined world fanbase". Below he is drawn with an angry and frustrated expression, the text reads "... IF there were any other readers." Below that is another small drawing of kdj leaning against the wall looking defeated.
          [/quote]

          hmm

          "#orv":[https://tumblr.com/tagged/orv] "#myart":[https://tumblr.com/tagged/myart] "#ok back 2 school":[https://tumblr.com/tagged/ok%20back%202%20school] "#tentatively... i still have to get to the hsy part of the reread so i can draw hsy💜":[https://tumblr.com/tagged/tentatively...%20i%20still%20have%20to%20get%20to%20the%20hsy%20part%20of%20the%20reread%20so%20i%20can%20draw%20hsy💜]
        EOS
      )
    end

    context "A commentary with alt text containing quote marks" do
      strategy_should_work(
        "https://dumpsterf11re.tumblr.com/post/745620363722047488",
        image_urls: %w[https://64.media.tumblr.com/b823b6e057a6cca109a0b081d541b1e2/e6da9f752eeebab0-96/s21000x21000/64688ba897ef51f3928c4e24ac4901531c6f5144.png],
        media_files: [{ file_size: 543_995 }],
        page_url: "https://dumpsterf11re.tumblr.com/post/745620363722047488",
        profile_url: "https://dumpsterf11re.tumblr.com",
        profile_urls: %w[https://dumpsterf11re.tumblr.com https://www.tumblr.com/blog/view/t:vPXd0r79e463nDNNLOuQ0w],
        display_name: nil,
        username: "dumpsterf11re",
        published_at: Time.parse("2024-03-22T03:43:10.000000Z"),
        updated_at: nil,
        tags: [
          ["dungeon meshi", "https://tumblr.com/tagged/dungeon%20meshi"],
          ["tw blood", "https://tumblr.com/tagged/tw%20blood"],
          ["july says things", "https://tumblr.com/tagged/july%20says%20things"],
          ["july draws things", "https://tumblr.com/tagged/july%20draws%20things"],
          ["my art", "https://tumblr.com/tagged/my%20art"],
          ["marcille", "https://tumblr.com/tagged/marcille"],
          ["chilchuck", "https://tumblr.com/tagged/chilchuck"],
          ["fanart", "https://tumblr.com/tagged/fanart"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          h6. Image description

          Chilchuck from Dungeon Meshi yells at Marcille, and in his speech bubble is a screenshot of a Tumblr post saying "bro stop chanting in dead languages you're scaring the hoes", and a blood-stained Marcille standing over a dark magic circle replies with another screenshot saying "im summoning the hoes fool"
          [/quote]

          "#dungeon meshi":[https://tumblr.com/tagged/dungeon%20meshi] "#tw blood":[https://tumblr.com/tagged/tw%20blood] "#july says things":[https://tumblr.com/tagged/july%20says%20things] "#july draws things":[https://tumblr.com/tagged/july%20draws%20things] "#my art":[https://tumblr.com/tagged/my%20art] "#marcille":[https://tumblr.com/tagged/marcille] "#chilchuck":[https://tumblr.com/tagged/chilchuck] "#fanart":[https://tumblr.com/tagged/fanart]
        EOS
      )
    end

    # https://github.com/danbooru/danbooru/issues/6290
    context "A commentary with alt text containing multiple lines with double quotes" do
      strategy_should_work(
        "https://mokadevs.tumblr.com/post/809014356759248896/so-distant",
        image_urls: %w[https://64.media.tumblr.com/51b05501aa7e3c7aaac9f355b6ce326f/fc3ea454fa03226e-5d/s21000x21000/7f14258a4ebff9531ea85328393f8a991a12d925.png],
        media_files: [{ file_size: 1_098_332 }],
        page_url: "https://mokadevs.tumblr.com/post/809014356759248896",
        profile_url: "https://mokadevs.tumblr.com",
        profile_urls: %w[https://mokadevs.tumblr.com https://www.tumblr.com/blog/view/t:HImJ2f8IKL_30f9aVMLPLA],
        display_name: nil,
        username: "mokadevs",
        published_at: Time.parse("2026-02-19T21:23:33.000000Z"),
        updated_at: nil,
        tags: [
          ["fiamos", "https://tumblr.com/tagged/fiamos"],
          ["arknights", "https://tumblr.com/tagged/arknights"],
          ["mostima", "https://tumblr.com/tagged/mostima"],
          ["fiammetta", "https://tumblr.com/tagged/fiammetta"],
          ["kiki draws", "https://tumblr.com/tagged/kiki%20draws"],
          ["minifemslashfeb2026", "https://tumblr.com/tagged/minifemslashfeb2026"],
          ["yyyyep this was coming", "https://tumblr.com/tagged/yyyyep%20this%20was%20coming"],
          ["yyyyyyyyyyyyyyyyyyyep.", "https://tumblr.com/tagged/yyyyyyyyyyyyyyyyyyyep."],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          h6. Image description

          art of fiammetta and mostima from the game arknights. it is a comic. read top to down, it reads:
          "i hated it. the part of me that's still good even hates it for the right reasons"
          "when you couldn't look me in the eye, i thought:"
          "you'll turn into everyone else in this @#$%ing place"
          "what an idiot i was. i should've been terrible from the start. i should've been relieved."
          "this distance is the most honest anyone will ever be with me."
          [/quote]

          "so distant":[https://ministarfruit.tumblr.com/post/802726575387836416/im-getting-asks-about-whats-allowed-and-not]

          "#fiamos":[https://tumblr.com/tagged/fiamos] "#arknights":[https://tumblr.com/tagged/arknights] "#mostima":[https://tumblr.com/tagged/mostima] "#fiammetta":[https://tumblr.com/tagged/fiammetta] "#kiki draws":[https://tumblr.com/tagged/kiki%20draws] "#minifemslashfeb2026":[https://tumblr.com/tagged/minifemslashfeb2026] "#yyyyep this was coming":[https://tumblr.com/tagged/yyyyep%20this%20was%20coming] "#yyyyyyyyyyyyyyyyyyyep.":[https://tumblr.com/tagged/yyyyyyyyyyyyyyyyyyyep.]
        EOS
      )
    end

    context "A commentary with nested reblogs" do
      setup do
        # XXX switch for a working link
        skip "Protected link now, not accessible via api."
      end

      strategy_should_work(
        "https://www.tumblr.com/shortgremlinman/707877745599905792/get-asked-idiot",
        image_urls: %w[https://64.media.tumblr.com/a2d9051a56877325cc97dd1d4a44b335/29c31c5d4773345f-37/s21000x21000/e01081a0c6cf5a6f4bd78862130e1b7cef0d861d.jpg],
        media_files: [{ file_size: 878_445 }],
        page_url: "https://shortgremlinman.tumblr.com/post/707877745599905792",
        profile_url: "https://shortgremlinman.tumblr.com",
        profile_urls: %w[https://shortgremlinman.tumblr.com],
        display_name: nil,
        username: "shortgremlinman",
        published_at: Time.parse("2023-01-30T13:20:25.000000Z"),
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [quote]
          Anonymous asked:

          Get asked. Idiot
          [/quote]

          [quote]
          "mlarayoukai-archive":[https://mlarayoukai-archive.tumblr.com/post/705514137627852800] answered:

          Get answered. Idiot
          [/quote]

          [quote]
          "mlarayoukai-archive":[https://mlarayoukai-archive.tumblr.com/post/705515061923479553]:

          "[image]":[https://64.media.tumblr.com/7f86ced76c3bdb3d1f7e37b94300a0f8/8a2f1b95cb77a442-0c/s640x960/b61020fc02ca7d336ef607d9e92b9640664bcf75.jpg]

          Get screenshotted. Idiot
          [/quote]

          [quote]
          "leafgreen6":[https://leafgreen6.tumblr.com/post/705541898577821696]:

          Get reblogged. Idiot
          [/quote]

          [quote]
          "secondimpact":[https://secondimpact.tumblr.com/post/707478301796614144]:

          [quote]
          h6. Image description

          Text ID: #Get tagged #Idiot
          [/quote]

          Get peer reviewed. Idiot.
          [/quote]

          [quote]
          "leonardburton":[https://leonardburton.tumblr.com/post/707502587639939072]:

          [image description:

          1. a screenshot of a reply that reads “Get replied. Idiot”

          2. a screenshot of tumblr tags reading “#get tagged #idiot”/ end ID]

          get image described. idiot
          [/quote]

          [quote]
          "professionalchaoticdumbass":[https://professionalchaoticdumbass.tumblr.com/post/707743740292382721]:

          get polled.

          * idiot.
          * idiot.
          [/quote]

          [quote]
          "chongoblog":[https://chongoblog.tumblr.com/post/707833854516396032]:

          "[image]":[https://64.media.tumblr.com/f6a26f624875be4f1d367abfef0e37b1/f75fe728063ddfea-79/s640x960/3f62c9e9166ccf7df919a563c1bb7902673cb3a0.png]
          [/quote]

          [quote]
          "spinji":[https://spinji.tumblr.com/post/707835443054592000]:

          "[image]":[https://64.media.tumblr.com/e4a1800a1be40f81acf00eebe43107b9/81439051814a73c3-7c/s640x960/7b483b9d0b74c63910d5de276e53e0fba3231b2a.jpg]
          [/quote]

          [quote]
          "totallyjazzed":[https://totallyjazzed.tumblr.com/post/707835856285843456]:

          "[image]":[https://64.media.tumblr.com/f27e13b72ea6b435e96ca087bc8efa7e/adadfdda93422e04-54/s640x960/96e6f10ba5d86ced934f4bea52bb8e53b2466bad.png]
          [/quote]

          Get photographed. Idiot
        EOS
      )
    end

    context "A commentary with <small> tags inside links" do
      strategy_should_work(
        "https://caffichai.tumblr.com/post/743006177203535872",
        image_urls: %w[https://64.media.tumblr.com/093b7b2dba761db89d5c5f5eff7fe456/915afacdf5372215-92/s21000x21000/8e57fae3d6096c0aa7e604365f45831c18182aa8.png],
        page_url: "https://caffichai.tumblr.com/post/743006177203535872",
        profile_url: "https://caffichai.tumblr.com",
        profile_urls: %w[https://caffichai.tumblr.com https://www.tumblr.com/blog/view/t:UInRyN6I050v-qgmAeJszQ],
        display_name: nil,
        username: "caffichai",
        published_at: Time.parse("2024-02-22T07:11:48.000000Z"),
        updated_at: nil,
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          FEater!

          I made the executive decision to draw her even though she didn’t win the poll. Thanks to the anon for the suggestion!

          [tn]Also, the way pandas metabolize their food to gain fat and muscle is "fascinating":[https://www.scmp.com/news/people-culture/environment/article/3164671/why-are-pandas-so-chonky-despite-their-vegan-diet]! [/tn]

          [tn]"Hey, if you’re here, check this out!":[https://www.tumblr.com/caffichai/751605936379101184/food-bank-fundraiser?source=share][/tn]

          "#like her outfit":[https://tumblr.com/tagged/like%20her%20outfit] "#Also I think it's funny that they made the bear-girls in arknights skinny! Bears are legendary fat and jacked!!":[https://tumblr.com/tagged/Also%20I%20think%20it's%20funny%20that%20they%20made%20the%20bear-girls%20in%20arknights%20skinny!%20Bears%20are%20legendary%20fat%20and%20jacked!!] "#and also the fact that she's a martial artist and foodie":[https://tumblr.com/tagged/and%20also%20the%20fact%20that%20she's%20a%20martial%20artist%20and%20foodie] "#FEater":[https://tumblr.com/tagged/FEater] "#Arknights":[https://tumblr.com/tagged/Arknights] "#pixel":[https://tumblr.com/tagged/pixel] "#pixel art":[https://tumblr.com/tagged/pixel%20art] "#digital art":[https://tumblr.com/tagged/digital%20art] "#artists on tumblr":[https://tumblr.com/tagged/artists%20on%20tumblr] "#art":[https://tumblr.com/tagged/art] "#Panda":[https://tumblr.com/tagged/Panda] "#Fat girl fthrusday":[https://tumblr.com/tagged/Fat%20girl%20fthrusday]
        EOS
      )
    end

    context "A deleted or nonexistent post" do
      strategy_should_work(
        "http://shimetsukage.tumblr.com/post/176805588268/20180809-ssb-coolboy",
        image_urls: [],
        page_url: "https://shimetsukage.tumblr.com/post/176805588268",
        profile_url: "https://shimetsukage.tumblr.com",
        profile_urls: %w[https://shimetsukage.tumblr.com],
        display_name: nil,
        username: "shimetsukage",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A tumblr.com/blog/view/t:$blog_id URL" do
      strategy_should_work(
        "https://www.tumblr.com/blog/view/t:7I5Cq_DolqS08wVfIm7Asg",
        image_urls: [],
        page_url: nil,
        profile_url: "https://www.tumblr.com/blog/view/t:7I5Cq_DolqS08wVfIm7Asg",
        profile_urls: %w[https://thisismygirlfriendatkaguya.tumblr.com https://www.tumblr.com/blog/view/t:7I5Cq_DolqS08wVfIm7Asg],
        display_name: nil,
        username: "thisismygirlfriendatkaguya",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A tumblr.com/blog/view/t:$blog_id URL for a nonexistent blog" do
      strategy_should_work(
        "https://www.tumblr.com/blog/view/t:AAAAAAAAAAAAAAAAAAAAAA",
        image_urls: [],
        page_url: nil,
        profile_url: "https://www.tumblr.com/blog/view/t:AAAAAAAAAAAAAAAAAAAAAA",
        profile_urls: %w[https://www.tumblr.com/blog/view/t:AAAAAAAAAAAAAAAAAAAAAA],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end
  end
end
