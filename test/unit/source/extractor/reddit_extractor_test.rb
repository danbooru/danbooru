require "test_helper"

module Source::Tests::Extractor
  class RedditExtractorTest < ActiveSupport::ExtractorTestCase
    context "A reddit gallery post" do
      strategy_should_work(
        "https://www.reddit.com/gallery/ttyccp",
        image_urls: [
          "https://i.redd.it/p5utgk06ryq81.png",
          "https://i.redd.it/qtdv0k06ryq81.png",
          "https://i.redd.it/0m8f6k06ryq81.png",
          "https://i.redd.it/oc5y8k06ryq81.png",
        ],
        media_files: [
          { file_size: 608_908 },
          { file_size: 699_898 },
          { file_size: 535_822 },
          { file_size: 940_616 },
        ],
        page_url: "https://www.reddit.com/r/arknights/comments/ttyccp/maria_nearl_versus_the_leftarmed_knight_dankestsin/",
        profile_url: "https://www.reddit.com/user/Darksin31",
        profile_urls: %w[https://www.reddit.com/user/Darksin31],
        display_name: "Darksin31",
        username: "Darksin31",
        artist_name: "Darksin31",
        published_at: nil,
        updated_at: nil,
        tag_name: "darksin31",
        other_names: ["Darksin31"],
        tags: [
          ["OC Fanart", "https://www.reddit.com/r/arknights/?f=flair_name:\"OC%20Fanart\""],
        ],
        dtext_artist_commentary_title: "Maria Nearl Versus the Left-Armed Knight (@dankestsin)",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit post with an embedded video that hasn't finished processing" do
      strategy_should_work(
        "https://www.reddit.com/r/LoveNikki/comments/1y6jsdd/cn_nikkis_birthday_2026_suit/",
        image_urls: %w[https://i.redd.it/2r9k337pg85i1.jpeg],
        media_files: [{ file_size: 578_305 }],
        page_url: "https://www.reddit.com/r/LoveNikki/comments/1y6jsdd/cn_nikkis_birthday_2026_suit/",
        profile_url: "https://www.reddit.com/user/DarkLadyRebel",
        profile_urls: %w[https://www.reddit.com/user/DarkLadyRebel],
        display_name: "DarkLadyRebel",
        username: "DarkLadyRebel",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Information", "https://www.reddit.com/r/LoveNikki/?f=flair_name:\"Information\""],
        ],
        dtext_artist_commentary_title: "CN Nikki's Birthday 2026 Suit",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          CN is getting this free suit for Nikki's birthday this year!

          "Image Album":[https://ibb.co/album/zGGtz0]

          This Festival suit comes with a makeup, posed dress, and 4 moveable accessories.

          "[image]":[https://i.redd.it/2r9k337pg85i1.jpeg]

          "Promo Video":[https://reddit.com/link/1y6jsdd/video/q8yib9bqg85i1/player]
        EOS
      )
    end

    context "A reddit post with an embedded video" do
      strategy_should_work(
        "https://www.reddit.com/r/LoveNikki/comments/1xqs0bn/cn_tales_of_the_underworld_hell_event/",
        # TODO: image_urls is wrong. It should include the video's DASH playlist URL, once DASH is supported.
        image_urls: [
          "https://i.redd.it/yvl9bpz44c0i1.jpeg",
          "https://i.redd.it/1l6j3irr3c0i1.jpeg",
          "https://i.redd.it/j2e2sytp3c0i1.jpeg",
          "https://i.redd.it/j96tp2wu3c0i1.jpeg",
          "https://i.redd.it/u28sn8bn3c0i1.jpeg",
          # "https://v.redd.it/595r6zql3c0i1/DASHPlaylist.mpd",
          "https://i.redd.it/qt5xabu24c0i1.jpeg",
          "https://i.redd.it/39wqao814c0i1.jpeg",
          "https://i.redd.it/d8smxmft3c0i1.jpeg",
          "https://i.redd.it/qp12qmnw3c0i1.jpeg",
          "https://i.redd.it/6ckzcaq64c0i1.jpeg",
        ],
        media_files: [
          { file_size: 676_307 },
          { file_size: 354_779 },
          { file_size: 111_512 },
          { file_size: 461_109 },
          { file_size: 97_242 },
          { file_size: 594_841 },
          { file_size: 683_920 },
          { file_size: 471_533 },
          { file_size: 332_039 },
          { file_size: 483_954 },
        ],
        page_url: "https://www.reddit.com/r/LoveNikki/comments/1xqs0bn/cn_tales_of_the_underworld_hell_event/",
        profile_url: "https://www.reddit.com/user/DarkLadyRebel",
        profile_urls: %w[https://www.reddit.com/user/DarkLadyRebel],
        display_name: "DarkLadyRebel",
        username: "DarkLadyRebel",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Information", "https://www.reddit.com/r/LoveNikki/?f=flair_name:\"Information\""],
        ],
        dtext_artist_commentary_title: "CN Tales of the Underworld Hell Event",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          CN has announced a 4th hell for the year!

          "Main Suit Image Album":[https://photos.app.goo.gl/sVjvQApd1Ec77Pvg8]

          "Battlepass & SSR Items Image Album":[https://photos.app.goo.gl/Ye9nNofnSWpEpGv56]

          [b]Format[/b]

          * Pull in the hell to receive super rare items, minor suit parts, diamonds, gold, and stamina
          * Reach nodes to get the story suits
          * Complete all 3 story suits to obtain the yellow frame
          * Rank in the top 200 to obtain the red frame

          [b]Return to Origin[/b]

          * Suit comes with a makeup, posed dress, face accessory, talisman, and 4 moveable accessories.

          "[image]":[https://i.redd.it/6ckzcaq64c0i1.jpeg]

          [b]Netherworld Radiance[/b]

          * Suit comes with a makeup, 2 special effects dresses, talisman face accessory, 2 animated handhelds, animated waist accessory, 2 animated accessories, and 2 special effects accessories.
          * Animated background is awarded upon suit completion

          "[image]":[https://i.redd.it/yvl9bpz44c0i1.jpeg]

          [b]Underworld Luminary[/b]

          * Suit comes with a makeup, 2 special effects dresses, animated skull face accessory, special effects coat, special effects waist accessory, 2 animated accessories, 1 special effects accessory, and 1 moveable accessory.
          * Animated background is awarded upon suit completion

          "[image]":[https://i.redd.it/qt5xabu24c0i1.jpeg]

          [b]SSR Items[/b]

          * There are 3 animated accessories and 1 special effects accessory
          * Display suit and makeup are not included

          "[image]":[https://i.redd.it/39wqao814c0i1.jpeg]

          [b]Battlepass Recharge[/b]

          * Spend 18 yuan (~$3 USD) to unlock the battlepass. Reach the battlepass milestones to receive additional pulls in the hell and the suit Upholding Righteousness
          * This Cloud suit comes with 2 posed coats. Makeup not included.

          "[image]":[https://i.redd.it/qp12qmnw3c0i1.jpeg]

          [b]Minor Suit - Cloud[/b]

          * Makeup is not included

          "[image]":[https://i.redd.it/j96tp2wu3c0i1.jpeg]

          [b]Minor Suit - Cloud[/b]

          * Makeup is not included

          "[image]":[https://i.redd.it/d8smxmft3c0i1.jpeg]

          [b]Minor Suit - Cloud[/b]

          * Makeup is not included

          "[image]":[https://i.redd.it/1l6j3irr3c0i1.jpeg]

          [b]Avatar Frame - Ranking[/b]

          * Rank in the top 200 to receive the avatar frame

          "[image]":[https://i.redd.it/j2e2sytp3c0i1.jpeg]

          [b]Avatar Frame - Completion[/b]

          * Complete the 3 main suits to receive the avatar frame

          "[image]":[https://i.redd.it/u28sn8bn3c0i1.jpeg]

          [b]Promo Video[/b]

          <https://reddit.com/link/1xqs0bn/video/595r6zql3c0i1/player>
        EOS
      )
    end

    context "A reddit multi-image post" do
      strategy_should_work(
        "https://www.reddit.com/r/leagueoflegends/comments/e7yzhe/pulling_ahris_cheeks/",
        image_urls: %w[
          https://i.redd.it/hpe45fcwzg341.jpg
          https://i.redd.it/3edn5rjvzg341.png
          https://i.redd.it/7yydis0zxg341.png
        ],
        media_files: [
          { file_size: 397_084 },
          { file_size: 478_971 },
          { file_size: 501_993 },
        ],
        page_url: "https://www.reddit.com/r/leagueoflegends/comments/e7yzhe/pulling_ahris_cheeks/",
        profile_url: "https://www.reddit.com/user/MelancholicMelanie",
        profile_urls: %w[https://www.reddit.com/user/MelancholicMelanie],
        display_name: "MelancholicMelanie",
        username: "MelancholicMelanie",
        artist_name: "MelancholicMelanie",
        published_at: nil,
        updated_at: nil,
        tag_name: "melancholicmelanie",
        other_names: ["MelancholicMelanie"],
        tags: [],
        dtext_artist_commentary_title: "Pulling Ahri's Cheeks",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          I found these adorable drawings on Tumblr. If you find any more like these please send them my way :3

          "[image]":[https://i.redd.it/hpe45fcwzg341.jpg]

          "[image]":[https://i.redd.it/3edn5rjvzg341.png]

          "[image]":[https://i.redd.it/7yydis0zxg341.png]
        EOS
      )
    end

    context "A reddit post with username instead of subreddit" do
      strategy_should_work(
        "https://www.reddit.com/user/blank_page_drawings/comments/nfjz0d/a_sleepy_orc/",
        image_urls: %w[https://i.redd.it/ruh00hxilxz61.png],
        media_files: [{ file_size: 1_837_090 }],
        page_url: "https://www.reddit.com/user/blank_page_drawings/comments/nfjz0d/a_sleepy_orc/",
        profile_url: "https://www.reddit.com/user/blank_page_drawings",
        profile_urls: %w[https://www.reddit.com/user/blank_page_drawings],
        display_name: "blank_page_drawings",
        username: "blank_page_drawings",
        artist_name: "blank_page_drawings",
        published_at: nil,
        updated_at: nil,
        tag_name: "blank_page_drawings",
        other_names: ["blank_page_drawings"],
        tags: [],
        dtext_artist_commentary_title: "A sleepy orc",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit post with username but no title" do
      strategy_should_work(
        "https://www.reddit.com/user/blank_page_drawings/comments/nfjz0d/a_sleepy_orc/",
        image_urls: %w[https://i.redd.it/ruh00hxilxz61.png],
        media_files: [{ file_size: 1_837_090 }],
        page_url: "https://www.reddit.com/user/blank_page_drawings/comments/nfjz0d/a_sleepy_orc/",
        profile_url: "https://www.reddit.com/user/blank_page_drawings",
        profile_urls: %w[https://www.reddit.com/user/blank_page_drawings],
        display_name: "blank_page_drawings",
        username: "blank_page_drawings",
        artist_name: "blank_page_drawings",
        published_at: nil,
        updated_at: nil,
        tag_name: "blank_page_drawings",
        other_names: ["blank_page_drawings"],
        tags: [],
        dtext_artist_commentary_title: "A sleepy orc",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit post with an external image" do
      strategy_should_work(
        "https://www.reddit.com/r/yuri_jp/comments/1kis50l/七海_x_たきうみ/",
        image_urls: %w[],
        page_url: "https://www.reddit.com/r/yuri_jp/comments/1kis50l/七海_x_たきうみ/",
        profile_url: "https://www.reddit.com/user/praha_the_botv",
        profile_urls: %w[https://www.reddit.com/user/praha_the_botv],
        display_name: "praha_the_botv",
        username: "praha_the_botv",
        artist_name: "praha_the_botv",
        published_at: nil,
        updated_at: nil,
        tag_name: "praha_the_botv",
        other_names: ["praha_the_botv"],
        tags: [],
        dtext_artist_commentary_title: "七海 @x たきうみ",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A crosspost" do
      strategy_should_work(
        "https://www.reddit.com/gallery/yc0b8g",
        image_urls: [],
        page_url: "https://www.reddit.com/r/MonsterMusume/comments/yc0b8g/rachnera_moment/",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        artist_name: nil,
        published_at: nil,
        updated_at: nil,
        tag_name: nil,
        other_names: [],
        tags: [
          ["Meme/Shitpost", "https://www.reddit.com/r/MonsterMusume/?f=flair_name:\"Meme%2FShitpost\""],
        ],
        dtext_artist_commentary_title: "Rachnera moment",
        dtext_artist_commentary_desc: "",
      )
    end

    context "An age-restricted post" do
      strategy_should_work(
        "https://www.reddit.com/r/Genshin_Impact/comments/u9zilq/cookie_shinobu",
        image_urls: %w[https://i.redd.it/bxh5xkp088v81.jpg],
        media_files: [{ file_size: 490_282 }],
        page_url: "https://www.reddit.com/r/Genshin_Impact/comments/u9zilq/cookie_shinobu/",
        profile_url: "https://www.reddit.com/user/onethingidkwhy",
        profile_urls: %w[https://www.reddit.com/user/onethingidkwhy],
        display_name: "onethingidkwhy",
        username: "onethingidkwhy",
        artist_name: "onethingidkwhy",
        published_at: nil,
        updated_at: nil,
        tag_name: "onethingidkwhy",
        other_names: ["onethingidkwhy"],
        tags: [
          ["OC", "https://www.reddit.com/r/Genshin_Impact/?f=flair_name:\"OC\""],
        ],
        dtext_artist_commentary_title: "cookie shinobu",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A post from a banned subreddit" do
      strategy_should_work(
        "https://www.reddit.com/r/ArknightsHQ/comments/qoy11i/utages_beauty/",
        image_urls: [],
        page_url: "https://www.reddit.com/r/ArknightsHQ/comments/qoy11i/utages_beauty",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        artist_name: nil,
        published_at: nil,
        updated_at: nil,
        tag_name: nil,
        other_names: [],
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit image URL with a post from a banned subreddit as the referer" do
      strategy_should_work(
        "https://i.redd.it/p5utgk06ryq81.png",
        referer: "https://www.reddit.com/r/ArknightsHQ/comments/qoy11i/utages_beauty/",
        image_urls: %w[https://i.redd.it/p5utgk06ryq81.png],
        media_files: [{ file_size: 608_908 }],
        page_url: "https://www.reddit.com/r/ArknightsHQ/comments/qoy11i/utages_beauty",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit image" do
      strategy_should_work(
        "https://i.redd.it/oc5y8k06ryq81.png",
        image_urls: ["https://i.redd.it/oc5y8k06ryq81.png"],
        media_files: [{ file_size: 940_616 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit image sample" do
      strategy_should_work(
        "https://preview.redd.it/qtdv0k06ryq81.png?width=960&crop=smart&auto=webp&s=3b1505f76f3c8b7ce47da5ab2dd17c511d3c2a44",
        image_urls: ["https://i.redd.it/qtdv0k06ryq81.png"],
        media_files: [{ file_size: 699_898 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A redditmedia url" do
      setup { skip "Dead domain?" }

      strategy_should_work(
        "https://i.redditmedia.com/9cYFBDQ3QsqWnF9v7EhW5uOcQNHz1Ak9_E1zVNeSLek.png?s=6fee1bb56e7d926847dc3ece01a1ffd4",
        image_urls: ["https://i.redditmedia.com/9cYFBDQ3QsqWnF9v7EhW5uOcQNHz1Ak9_E1zVNeSLek.png?s=6fee1bb56e7d926847dc3ece01a1ffd4"],
        media_files: [{ file_size: 252_317 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "An external preview url" do
      strategy_should_work(
        "https://external-preview.redd.it/92G2gkb545UNlA-PywJqM_F-4TT0xngvmf_gb9sFDqk.jpg?auto=webp&s=0f1e3d0603dbaabe1ead7352202d0de1653d76f6",
        image_urls: ["https://external-preview.redd.it/92G2gkb545UNlA-PywJqM_F-4TT0xngvmf_gb9sFDqk.jpg?auto=webp&s=0f1e3d0603dbaabe1ead7352202d0de1653d76f6"],
        media_files: [{ file_size: 568_366 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit.com/media non-sample url" do
      strategy_should_work(
        "https://www.reddit.com/media?url=https%3A%2F%2Fi.redd.it%2Fds05uzmtd6d61.jpg",
        image_urls: ["https://i.redd.it/ds05uzmtd6d61.jpg"],
        media_files: [{ size: 248_183 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit.com/media sample url" do
      strategy_should_work(
        "https://www.reddit.com/media?url=https%3A%2F%2Fpreview.redd.it%2Fz90lvr65c11a1.jpg%3Fwidth%3D2569%26format%3Dpjpg%26auto%3Dwebp%26s%3D9a81537379db979c285e44b64a548014c45c6cc9",
        image_urls: ["https://i.redd.it/z90lvr65c11a1.jpg"],
        media_files: [{ size: 820_454 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit mobile app share url" do
      strategy_should_work(
        "https://www.reddit.com/r/tales/s/RtMDlrF5yo",
        image_urls: %w[https://i.redd.it/ds05uzmtd6d61.jpg],
        media_files: [{ file_size: 248_183 }],
        page_url: "https://www.reddit.com/r/tales/comments/l3oi00/drew_sheena_for_someone_after_a_long_art_block/",
        profile_url: "https://www.reddit.com/user/aelgis",
        profile_urls: %w[https://www.reddit.com/user/aelgis],
        display_name: "aelgis",
        username: "aelgis",
        artist_name: "aelgis",
        published_at: nil,
        updated_at: nil,
        tag_name: "aelgis",
        other_names: ["aelgis"],
        tags: [
          ["Fan Art", "https://www.reddit.com/r/tales/?f=flair_name:\"Fan%20Art\""],
        ],
        dtext_artist_commentary_title: "Drew Sheena for someone after a long art block :')",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit comment hidden in a large thread" do
      strategy_should_work(
        "https://www.reddit.com/r/anime/comments/1yvunbb/comment/19utic4vb3b42/",
        image_urls: [],
        page_url: "https://www.reddit.com/r/anime/comments/1yvunbb/comment/19utic4vb3b42",
        profile_url: "https://www.reddit.com/user/tiniestjazzhands",
        profile_urls: %w[https://www.reddit.com/user/tiniestjazzhands],
        display_name: "tiniestjazzhands",
        username: "tiniestjazzhands",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Good",
      )
    end

    context "A reddit mobile app share url for a comment" do
      strategy_should_work(
        "https://www.reddit.com/r/Gundam/s/8M6KpqaJz2",
        image_urls: %w[https://i.redd.it/78zbecxn6oyh1.jpeg],
        media_files: [{ file_size: 100_093 }],
        page_url: "https://www.reddit.com/r/Gundam/comments/1xjpj6i/comment/19rwc5anzrt0g",
        profile_url: "https://www.reddit.com/user/acvcani",
        profile_urls: %w[https://www.reddit.com/user/acvcani],
        display_name: "acvcani",
        username: "acvcani",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Found it.",
      )
    end

    context "A reddit image URL with a share url for a comment as the referer" do
      strategy_should_work(
        "https://i.redd.it/78zbecxn6oyh1.jpeg",
        referer: "https://www.reddit.com/r/Gundam/s/8M6KpqaJz2",
        image_urls: %w[https://i.redd.it/78zbecxn6oyh1.jpeg],
        media_files: [{ file_size: 100_093 }],
        page_url: "https://www.reddit.com/r/Gundam/comments/1xjpj6i/comment/19rwc5anzrt0g",
        profile_url: "https://www.reddit.com/user/acvcani",
        profile_urls: %w[https://www.reddit.com/user/acvcani],
        display_name: "acvcani",
        username: "acvcani",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Found it.",
      )
    end

    context "A reddit image URL with a share url as the referer" do
      strategy_should_work(
        "https://i.redd.it/ds05uzmtd6d61.jpg",
        referer: "https://www.reddit.com/r/tales/s/RtMDlrF5yo",
        image_urls: %w[https://i.redd.it/ds05uzmtd6d61.jpg],
        media_files: [{ file_size: 248_183 }],
        page_url: "https://www.reddit.com/r/tales/comments/l3oi00/drew_sheena_for_someone_after_a_long_art_block/",
        profile_url: "https://www.reddit.com/user/aelgis",
        profile_urls: %w[https://www.reddit.com/user/aelgis],
        display_name: "aelgis",
        username: "aelgis",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Fan Art", "https://www.reddit.com/r/tales/?f=flair_name:\"Fan%20Art\""],
        ],
        dtext_artist_commentary_title: "Drew Sheena for someone after a long art block :')",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit mobile app share url for a post on a profile" do
      strategy_should_work(
        "https://www.reddit.com/u/Tailhook91/s/w4yAMbtOYm",
        image_urls: %w[https://i.redd.it/vivrminbab6a1.jpg],
        media_files: [{ file_size: 163_146 }],
        page_url: "https://www.reddit.com/user/Tailhook91/comments/znfxbr/prove_it/",
        profile_url: "https://www.reddit.com/user/Tailhook91",
        profile_urls: %w[https://www.reddit.com/user/Tailhook91],
        display_name: "Tailhook91",
        username: "Tailhook91",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "“Prove it”",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit mobile app share url for a profile" do
      strategy_should_work(
        "https://www.reddit.com/u/Ichxgofuri/s/9LfNfEg6ND",
        image_urls: [],
        page_url: nil,
        profile_url: "https://www.reddit.com/user/Ichxgofuri",
        profile_urls: %w[https://www.reddit.com/user/Ichxgofuri],
        display_name: "Ichxgofuri",
        username: "Ichxgofuri",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A www.redditmedia.com/mediaembed/ URL" do
      strategy_should_work(
        "https://www.redditmedia.com/mediaembed/wi4nfq",
        image_urls: [],
        page_url: "https://www.reddit.com/r/nier/comments/wi4nfq/i_rebuilt_2bs_room_in_blender_and_made_ultrawide/",
        profile_url: "https://www.reddit.com/user/magisterium_art",
        profile_urls: %w[https://www.reddit.com/user/magisterium_art],
        display_name: "magisterium_art",
        username: "magisterium_art",
        artist_name: "magisterium_art",
        published_at: nil,
        updated_at: nil,
        tag_name: "magisterium_art",
        other_names: ["magisterium_art"],
        tags: [
          ["Fanart", "https://www.reddit.com/r/nier/?f=flair_name:\"Fanart\""],
        ],
        dtext_artist_commentary_title: "I rebuilt 2B's room in Blender and made ultrawide and 4K wallpapers out of it.",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit comment URL" do
      strategy_should_work(
        "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q/",
        image_urls: %w[https://i.redd.it/tvapvd0fph0d1.png],
        media_files: [{ file_size: 1_763_231 }],
        page_url: "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q",
        profile_url: "https://www.reddit.com/user/-Thu-",
        profile_urls: %w[https://www.reddit.com/user/-Thu-],
        display_name: "-Thu-",
        username: "-Thu-",
        artist_name: "-Thu-",
        published_at: nil,
        updated_at: nil,
        tag_name: "thu",
        other_names: ["-Thu-"],
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          How about some education from her instead?
        EOS
      )
    end

    context "A reddit image URL with a comment as the referer" do
      strategy_should_work(
        "https://i.redd.it/tvapvd0fph0d1.png",
        referer: "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q/",
        image_urls: %w[https://i.redd.it/tvapvd0fph0d1.png],
        media_files: [{ file_size: 1_763_231 }],
        page_url: "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/l43980q",
        profile_url: "https://www.reddit.com/user/-Thu-",
        profile_urls: %w[https://www.reddit.com/user/-Thu-],
        display_name: "-Thu-",
        username: "-Thu-",
        artist_name: "-Thu-",
        published_at: nil,
        updated_at: nil,
        tag_name: "thu",
        other_names: ["-Thu-"],
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          How about some education from her instead?
        EOS
      )
    end

    context "A reddit comment with an uploaded GIF" do
      strategy_should_work(
        "https://www.reddit.com/r/BocchiTheRock/comments/1yxw3mx/kita_and_bocchi_sharing_a_moment_asado0000/19uy7iotlfwat/",
        image_urls: %w[https://i.redd.it/fydw0gk5ovai1.gif],
        media_files: [{ file_size: 215_364 }],
        page_url: "https://www.reddit.com/r/BocchiTheRock/comments/1yxw3mx/comment/19uy7iotlfwat",
        profile_url: "https://www.reddit.com/user/bokita_",
        profile_urls: %w[https://www.reddit.com/user/bokita_],
        display_name: "bokita_",
        username: "bokita_",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    # XXX Giphy GIFs aren't supported yet.
    context "A reddit comment with a Giphy GIF" do
      strategy_should_work(
        "https://www.reddit.com/r/BocchiTheRock/comments/1yu3x5f/drunk_bocchi_suwaneko10/19upo2ekqci0x/",
        image_urls: [],
        page_url: "https://www.reddit.com/r/BocchiTheRock/comments/1yu3x5f/comment/19upo2ekqci0x",
        profile_url: "https://www.reddit.com/user/Visible_Tension_3171",
        profile_urls: %w[https://www.reddit.com/user/Visible_Tension_3171],
        display_name: "Visible_Tension_3171",
        username: "Visible_Tension_3171",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Source : <https://x.com/suwaneko10/status/2136790717246607396?9W=TWfbBk6mJRXPShLVOH0&s=20>

          <https://giphy.com/gifs/HEPHaGZxj4SuMSK0QL>
        EOS
      )
    end

    context "A reddit comment on a profile post" do
      strategy_should_work(
        "https://www.reddit.com/user/TomaszPoliszuk/comments/je4h4x/magsafe_controller/g9ce8si/",
        image_urls: [],
        page_url: "https://www.reddit.com/user/TomaszPoliszuk/comments/je4h4x/comment/g9ce8si",
        profile_url: "https://www.reddit.com/user/KibSquib47",
        profile_urls: %w[https://www.reddit.com/user/KibSquib47],
        display_name: "KibSquib47",
        username: "KibSquib47",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Can you add support for smart battery cases? And have an option to either add it up to 200%, show the average percent like Quanta does, or show them separately (ex: \"90+50% Charged\")?",
      )
    end

    context "A reddit comment by a deleted user" do
      strategy_should_work(
        "https://www.reddit.com/r/tales/comments/l3oi00/drew_sheena_for_someone_after_a_long_art_block/gkrryf2/",
        image_urls: [],
        page_url: "https://www.reddit.com/r/tales/comments/l3oi00/comment/gkrryf2",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "This is lovely! I like the soft colors. The world always needs more Sheena love, thank you for sharing.",
      )
    end

    context "A nonexistent reddit comment" do
      strategy_should_work(
        "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/zzzzzzz/",
        image_urls: [],
        page_url: "https://www.reddit.com/r/BocchiTheRock/comments/1cruel0/comment/zzzzzzz",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit comment image URL" do
      strategy_should_work(
        "https://preview.redd.it/thank-you-for-the-great-responses-to-my-seika-drawings-here-v0-tvapvd0fph0d1.png?width=2549&format=png&auto=webp&s=115a8f1c99df4a0ddb8c61f769a28548abe4ee17",
        image_urls: %w[https://i.redd.it/tvapvd0fph0d1.png],
        media_files: [{ file_size: 1_763_231 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A reddit post with rich text commentary" do
      strategy_should_work(
        "https://www.reddit.com/r/grandorder/comments/1cnaruv/cerejeira_relaxing_commission/",
        image_urls: %w[https://i.redd.it/vsdab04cq8zc1.jpeg],
        media_files: [{ file_size: 294_559 }],
        page_url: "https://www.reddit.com/r/grandorder/comments/1cnaruv/cerejeira_relaxing_commission/",
        profile_url: "https://www.reddit.com/user/Yatsu003",
        profile_urls: %w[https://www.reddit.com/user/Yatsu003],
        display_name: "Yatsu003",
        username: "Yatsu003",
        artist_name: "Yatsu003",
        published_at: nil,
        updated_at: nil,
        tag_name: "yatsu003",
        other_names: ["Yatsu003"],
        tags: [
          ["Fluff", "https://www.reddit.com/r/grandorder/?f=flair_name:\"Fluff\""],
        ],
        dtext_artist_commentary_title: "Cerejeira relaxing (commission)",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Just imagine her taking a load off after a stressful day.

          Artist: @kyriamask
        EOS
      )
    end

    context "A reddit post with a complex commentary with embedded images" do
      strategy_should_work(
        "https://www.reddit.com/r/LearnToReddit/comments/qgk0nt/how_to_format_posts_and_comments/",
        image_urls: %w[
          https://i.redd.it/vcpxapxpcxoe1.png
          https://i.redd.it/q9m395duxvv71.png
        ],
        media_files: [
          { file_size: 17_206 },
          { file_size: 3_996 },
        ],
        page_url: "https://www.reddit.com/r/LearnToReddit/comments/qgk0nt/how_to_format_posts_and_comments/",
        profile_url: "https://www.reddit.com/user/SolariaHues",
        profile_urls: %w[https://www.reddit.com/user/SolariaHues],
        display_name: "SolariaHues",
        username: "SolariaHues",
        artist_name: "SolariaHues",
        published_at: nil,
        updated_at: nil,
        tag_name: "solariahues",
        other_names: ["SolariaHues"],
        tags: [
          ["LTR Guide", "https://www.reddit.com/r/LearnToReddit/?f=flair_name:\"LTR%20Guide\""],
        ],
        dtext_artist_commentary_title: "How to format posts and comments",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          h1. Formatting on desktop

          [b]On desktop[/b] the rich text editor is the default mode for post and comment creation and means you can use the formatting buttons, though you can switch to markdown mode if you wish.

          In this image (below), the blue circle shows the button (Aa) to reveal the formatting bar (across the top) if it is not visible.

          And the option, in the red rectangle, to switch to markdown if you prefer.

          "[image]":[https://i.redd.it/vcpxapxpcxoe1.png]

          When in markdown mode, a button will appear to move back to the rich text editor.

          Each formatting button does something different. Hover your pointer over them to see what they do.

          In order, the formatting buttons are:

          Bold, Italics, Strikethrough, Superscript, Heading, Link, Bullets, Numbered bullets, quote, Inline code, code block, Table, Spoiler, and for posts only, also; Image, Video, and/or the overflow menu. On comments, options for images, gifs, and emojis are at the bottom.

          [i]Which buttons are available can depend on the types of content a community allows when it comes to media.[/i]

          They work much like the formatting buttons in a Word document editor.

          h1. Markdown formatting

          [b]In old Reddit, on mobile, or markdown mode[/b] you'll need to use the Markdown language to format your posts and comments (some 3rd party mobile apps for Reddit have a few formatting buttons).

          In old Reddit there is a Formatting help button which brings up some formatting options to help you.

          "[image]":[https://i.redd.it/q9m395duxvv71.png]

          Here are some common uses:

          [i]Italics[/i] are created using single asterix around the word you wish to italicise [code]*italics*[/code]

          [b]Bold[/b] is the same but with double the asterix’ [code]**Bold**[/code]

          For lists use an asterix, plus, or minus as your bullet points [code]+ List item[/code]

          * List item 1
          * List item 2

          For spoilers, use [code]>!spoiler!<[/code] which becomes [spoiler]spoiler[/spoiler] <--click or tap

          (make sure not to leave a space between [code]>![/code] and your text or the formatting won't work correctly for those viewing old.reddit)

          To insert a link use [code][link](https://www.reddit.com/wiki/markdown)[/code] , which becomes: "link":[https://www.reddit.com/wiki/markdown]

          For quotes start the paragraph you're quoting with `>`

          [code]>this is the start of a paragraph[/code]

          [quote]
          this is the start of a paragraph
          [/quote]

          h1. More markdown

          For further formatting help see: "Reddit's guide":[https://www.reddit.com/wiki/markdown] | "Reddit's commenting guide":[https://www.reddit.com/wiki/commenting] | "Raerth's guide":[https://www.reddit.com/r/raerth/comments/cw70q/reddit_comment_formatting/] | "Markdown primer":[https://www.reddit.com/r/reddit.com/comments/6ewgt/reddit_markdown_primer_or_how_do_you_do_all_that/c03nik6/] | "Preview your post":[https://redditpreview.com]

          [b]Or to tag another Redditor or subreddit:[/b]

          For Subreddits, you start with r/ and fill in the sub name and it automatically links to the subreddit

          For usernames, you use u/ in the same way, similar to using @ on Twitter.

          For example "r/NewToReddit":[https://www.reddit.com/r/NewToReddit] or "u/llamageddon01":[https://www.reddit.com/u/llamageddon01]

          ---

          Edit - "our guide to sharing code using formatting":[https://www.reddit.com/r/LearnToReddit/comments/yynumu/how_to_share_code/]
        EOS
      )
    end

    context "A post with an Instagram link in the commentary" do
      setup { skip "TODO: fill in the expected values" }

      strategy_should_work(
        "https://www.reddit.com/r/recordoflodosswar/comments/1qdy7hk/my_fanart_of_deedlit/",
      )
    end
  end
end
