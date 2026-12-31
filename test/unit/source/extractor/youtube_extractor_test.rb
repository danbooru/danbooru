require "test_helper"

module Source::Tests::Extractor
  class YoutubeExtractorTest < ActiveSupport::ExtractorTestCase
    context "A community post sample image URL" do
      strategy_should_work(
        "https://yt3.ggpht.com/U3N1xsa0RLryoiEUvEug69qB3Ke8gSdqXOld3kEU6T8DGCTRnAZdqW9QDt4zSRDKq_Sotb0YpZqG0RY=s1600-rw-nd-v1",
        image_urls: %w[https://yt3.ggpht.com/U3N1xsa0RLryoiEUvEug69qB3Ke8gSdqXOld3kEU6T8DGCTRnAZdqW9QDt4zSRDKq_Sotb0YpZqG0RY=d],
        media_files: [{ file_size: 4_346_136 }],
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

    context "A community post full image URL" do
      strategy_should_work(
        "https://yt3.ggpht.com/U3N1xsa0RLryoiEUvEug69qB3Ke8gSdqXOld3kEU6T8DGCTRnAZdqW9QDt4zSRDKq_Sotb0YpZqG0RY=d",
        image_urls: %w[https://yt3.ggpht.com/U3N1xsa0RLryoiEUvEug69qB3Ke8gSdqXOld3kEU6T8DGCTRnAZdqW9QDt4zSRDKq_Sotb0YpZqG0RY=d],
        media_files: [{ file_size: 4_346_136 }],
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

    context "A community post image URL with a post referer" do
      strategy_should_work(
        "https://yt3.ggpht.com/4aUIQfric9Rg3xy5VqtwWCH6iZgVVKyMnsGJiVp7TQk166jKSSjTKgQyKVEgCz2bhGSAvG43fSgnrg=s1600",
        referer: "https://www.youtube.com/post/UgkxWevNfezmf-a7CRIO0haWiaDSjTI8mGsf",
        image_urls: %w[https://yt3.ggpht.com/4aUIQfric9Rg3xy5VqtwWCH6iZgVVKyMnsGJiVp7TQk166jKSSjTKgQyKVEgCz2bhGSAvG43fSgnrg=d],
        media_files: [{ file_size: 2_348_075 }],
        page_url: "https://www.youtube.com/post/UgkxWevNfezmf-a7CRIO0haWiaDSjTI8mGsf",
        profile_url: "https://www.youtube.com/@AmiyaAranha",
        profile_urls: %w[https://www.youtube.com/@AmiyaAranha https://www.youtube.com/channel/UCykMWf8B8I7c_jA8FTy2tGw],
        display_name: "Amiya Ch. アミヤ・アラニャ",
        username: "AmiyaAranha",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Present day.... Present time!! Nyehehhe
          Thanks for coming to the premiere! I am very happy with how things turned out!
          Art: @/in_NOCENT_
        EOS
      )
    end

    context "A community post image URL with a profile referer" do
      strategy_should_work(
        "https://yt3.ggpht.com/U3N1xsa0RLryoiEUvEug69qB3Ke8gSdqXOld3kEU6T8DGCTRnAZdqW9QDt4zSRDKq_Sotb0YpZqG0RY=s1600",
        referer: "https://www.youtube.com/@nonomaRui",
        image_urls: %w[https://yt3.ggpht.com/U3N1xsa0RLryoiEUvEug69qB3Ke8gSdqXOld3kEU6T8DGCTRnAZdqW9QDt4zSRDKq_Sotb0YpZqG0RY=d],
        media_files: [{ file_size: 4_346_136 }],
        page_url: nil,
        profile_url: "https://www.youtube.com/@nonomaRui",
        profile_urls: %w[https://www.youtube.com/@nonomaRui],
        display_name: nil,
        username: "nonomaRui",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A channel banner sample image URL" do
      strategy_should_work(
        "https://yt3.googleusercontent.com/NsA5K3ie2Xumot_5Eu-VUTG_v-xW5gKplU8aIBDyD0rGjtjzVWcjjG1zI7f0g3RtB-PzWW0s=w1060-fcrop64=1,00005a57ffffa5a8-k-c0xffffffff-no-nd-rj",
        image_urls: %w[https://yt3.googleusercontent.com/NsA5K3ie2Xumot_5Eu-VUTG_v-xW5gKplU8aIBDyD0rGjtjzVWcjjG1zI7f0g3RtB-PzWW0s=d],
        media_files: [{ file_size: 200_427 }],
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

    context "A playlist album cover image URL with a playlist referer" do
      strategy_should_work(
        "https://lh3.googleusercontent.com/-o3R2xYfE_i2CnlCKGuGdd_l2etaZUHo-pWraD83isUZdkZpBhdAdt5Q7oQGsRf5TFHpnr2i1wD1YKLrgA=w544-h544-l90-rj",
        referer: "https://music.youtube.com/playlist?list=OLAK5uy_noU123lqMHztLaZkpu00qEBr0thoaq1c4",
        image_urls: %w[https://lh3.googleusercontent.com/-o3R2xYfE_i2CnlCKGuGdd_l2etaZUHo-pWraD83isUZdkZpBhdAdt5Q7oQGsRf5TFHpnr2i1wD1YKLrgA=d],
        media_files: [{ file_size: 4_329_101 }],
        page_url: "https://music.youtube.com/playlist?list=OLAK5uy_noU123lqMHztLaZkpu00qEBr0thoaq1c4",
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

    context "A community post with a single image" do
      strategy_should_work(
        "https://www.youtube.com/channel/UCykMWf8B8I7c_jA8FTy2tGw/community?lb=UgkxWevNfezmf-a7CRIO0haWiaDSjTI8mGsf",
        image_urls: %w[https://yt3.ggpht.com/4aUIQfric9Rg3xy5VqtwWCH6iZgVVKyMnsGJiVp7TQk166jKSSjTKgQyKVEgCz2bhGSAvG43fSgnrg=d],
        media_files: [{ file_size: 2_348_075 }],
        page_url: "https://www.youtube.com/post/UgkxWevNfezmf-a7CRIO0haWiaDSjTI8mGsf",
        profile_url: "https://www.youtube.com/@AmiyaAranha",
        profile_urls: %w[https://www.youtube.com/@AmiyaAranha https://www.youtube.com/channel/UCykMWf8B8I7c_jA8FTy2tGw],
        display_name: "Amiya Ch. アミヤ・アラニャ",
        username: "AmiyaAranha",
        tag_name: "amiyaaranha",
        other_names: ["Amiya Ch. アミヤ・アラニャ", "AmiyaAranha"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Present day.... Present time!! Nyehehhe
          Thanks for coming to the premiere! I am very happy with how things turned out!
          Art: @/in_NOCENT_
        EOS
      )
    end

    context "A community post with multiple images" do
      strategy_should_work(
        "https://www.youtube.com/post/UgkxBkJE1Eu_6S9sADZF5IuK5MPRSWf4VVz3",
        image_urls: %w[
          https://yt3.ggpht.com/m1k56DLAc8bruHhGpLDmc-idXUF-mjBxDItnBMYBlEGRt5Y5ApgTAFcAimu9w0Gdq7dFyA1L7SWqFDg=d
          https://yt3.ggpht.com/jmTsfA4yq-et_6fucgiSB8rWcPuGm_oyCZ1nuL1m2poU510DW4H0IHItXycmGNFpnUTL0vNeuSHZosk=d
          https://yt3.ggpht.com/HazeswOR3AKZiCLMV8cgkI7kQAV7PGKT3iy3wAbmptwSETaWpMbQDzFYTLR2RI-TBZYVtzX8B0TF=d
        ],
        media_files: [
          { file_size: 2_623_193 },
          { file_size: 656_626 },
          { file_size: 723_309 },
        ],
        page_url: "https://www.youtube.com/post/UgkxBkJE1Eu_6S9sADZF5IuK5MPRSWf4VVz3",
        profile_url: "https://www.youtube.com/@Mirae_Somang",
        profile_urls: %w[https://www.youtube.com/@Mirae_Somang https://www.youtube.com/channel/UCkoNwhfCPUiWbkmoUoa7XNg],
        display_name: "Mirae Somang",
        username: "Mirae_Somang",
        tag_name: "mirae_somang",
        other_names: ["Mirae Somang", "Mirae_Somang"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          안녕하세요. 미래소망입니다.

          이번에는 아야와 하타테가 등장하는 짧은 애니메이션이 가까운 시일에 공개됩니다.
          물론 '미움받는 요괴 PART 2'는 같이 작업하고 있으며 약속대로 12.25일에 업로드 될 거에요.

          그리고 저는 주말에 자전거를 타고 잠시 여행 좀 다녀 오겠습니다.
          (작품 콘티는 이미 다 짜놨어요~)

          갔다 와서 작업할게요. 그럼 나중에 봐요! :)

          ---

          Hi, I'm Mirae Somang.

          a short animation featuring Aya and Hatate will be released soon.
          Of course, working on 'A Hated Youkai PART 2' and it will be released on December 25th as promised.

          And I'm going to go on a short trip on my bike this weekend.
          (I already have the storyboard ready~)

          I'll work on it after travel over. See you later :)
        EOS
      )
    end

    context "A community post with hashtags and external links" do
      strategy_should_work(
        "https://www.youtube.com/post/UgkxPM838FMMDlZd0fooRblYR4zysjfbgYhv",
        image_urls: %w[https://yt3.ggpht.com/-e3T7-xK0aboSxZZpSI4fXnerhFCXbCuL96zPIXgDd4u43jLsaKi4PrkPDn3BRiRTVXzD_YBUoLlt50=d],
        media_files: [{ file_size: 1_379_490 }],
        page_url: "https://www.youtube.com/post/UgkxPM838FMMDlZd0fooRblYR4zysjfbgYhv",
        profile_url: "https://www.youtube.com/@RitaKamishiro",
        profile_urls: %w[https://www.youtube.com/@RitaKamishiro https://www.youtube.com/channel/UCBJFsaCvgBa1a9BnEaxu97Q],
        display_name: "Rita Kamishiro",
        username: "RitaKamishiro",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["kamiscribble", "https://www.youtube.com/hashtag/kamiscribble"],
          ["神スクリブル", "https://www.youtube.com/hashtag/神スクリブル"],
          ["rkangel", "https://www.youtube.com/hashtag/rkangel"],
          ["rkエンジェル", "https://www.youtube.com/hashtag/rkエンジェル"],
          ["kameme", "https://www.youtube.com/hashtag/kameme"],
          ["カミーム", "https://www.youtube.com/hashtag/カミーム"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          💠Weekly Schedule 5.20.2024💠
          My Mental Health Awareness Month 2024 event is this week! Be sure to join us for the panels and charity concert~

          🎨: <https://x.com/popopopopo623>
          Fanart: "#Kamiscribble":[https://www.youtube.com/hashtag/kamiscribble] "#神スクリブル":[https://www.youtube.com/hashtag/神スクリブル]
          Fandom: "#RKangel":[https://www.youtube.com/hashtag/rkangel] "#RKエンジェル":[https://www.youtube.com/hashtag/rkエンジェル]
          Memes: "#KaMEME":[https://www.youtube.com/hashtag/kameme] "#カミーム":[https://www.youtube.com/hashtag/カミーム]
        EOS
      )
    end

    context "A community post with a truncated external link" do
      strategy_should_work(
        "https://www.youtube.com/post/UgkxLbD8u72F2lGR4HpmdianBopl1B7vhTPt",
        image_urls: [],
        page_url: "https://www.youtube.com/post/UgkxLbD8u72F2lGR4HpmdianBopl1B7vhTPt",
        profile_url: "https://www.youtube.com/@hololiveEnglish",
        profile_urls: %w[https://www.youtube.com/@hololiveEnglish https://www.youtube.com/channel/UCotXwY6s8pWmuWd_snKYjhg],
        display_name: "hololive English",
        username: "hololiveEnglish",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["holoserendipity", "https://www.youtube.com/hashtag/holoserendipity"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          🎉"#holoSerendipity":[https://www.youtube.com/hashtag/holoserendipity] Reminder Post🎉

          Less than 2 days to go until the EN Concert! 🥳

          📌If you're heading to the venue, be sure to keep an eye out for the latest announcements from our EN X : <https://x.com/hololive_En>

          📌And if you're planning to cheer on the talents from home, be sure to get your Streaming Tickets ready early too!
          <https://serendipity.hololivepro.com/ticket/>

          And last but not least, loop the Serendipity MV once more to get ready for the concert! ✨

          One time, in a lifetime! ✨
        EOS
      )
    end

    context "A Youtube video with hashtags, mentions, and external links" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=YZV4d6Ssqdo",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=YZV4d6Ssqdo",
        profile_url: "https://www.youtube.com/@ilekkim",
        profile_urls: %w[https://www.youtube.com/@ilekkim https://www.youtube.com/channel/UCl8FRguXVySAHDnKdqn3QOg],
        display_name: "ilekkim",
        username: "ilekkim",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["hololive", "https://www.youtube.com/hashtag/hololive"],
          ["hololiveenglish", "https://www.youtube.com/hashtag/hololiveenglish"],
          ["gigimurin", "https://www.youtube.com/hashtag/gigimurin"],
          ["hololiveen", "https://www.youtube.com/hashtag/hololiveen"],
        ],
        dtext_artist_commentary_title: "Gigi Remembers【Hololive Animation】",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          based on true events that happens during September 21st

          inspired by
          "@vensen5150":[https://www.youtube.com/@vensen5150]
          "@themathewflames":[https://www.youtube.com/@themathewflames]
          "@ColonelFanzipantzen":[https://www.youtube.com/@ColonelFanzipantzen]
          check out their amazing work its very cool and inspiring

          Models:
          Gigi @morandoblend
          Cece, Liz & IRyS @sunekosurisuri_
          Raora @syn0104
          Mori @genoge_cg
          Ina @tihi_a
          Bae @antro3dcg
          mmd.hololive.tv
          Hololive Office by @plum_wine_053
          Amelia Chibi @Om Abhyankar on sketchfab
          bloop @ayaelghan on sketchfab
          HoloCouncil Plushies @Seafoam on sketchfab
          Other assets and environments from sketchfab
          Made in Goo Engine 4.2
          Edited on Davinci Resolve
          Music: "September" by Earth, Wind and Fire

          Follow me on X/Twitter: <https://x.com/ilekkim>
          Support me: <https://ko-fi.com/ilekkim>

          Check the tubers in this video out!
          "@holoen_gigimurin":[https://www.youtube.com/@holoen_gigimurin], "@holoen_ceciliaimmergreen":[https://www.youtube.com/@holoen_ceciliaimmergreen], "@holoen_raorapanthera":[https://www.youtube.com/@holoen_raorapanthera],"@holoen_erbloodflame":[https://www.youtube.com/@holoen_erbloodflame], "@NerissaRavencroft":[https://www.youtube.com/@NerissaRavencroft], "@KosekiBijou":[https://www.youtube.com/@KosekiBijou], "@ShioriNovella":[https://www.youtube.com/@ShioriNovella], "@FUWAMOCOch":[https://www.youtube.com/@FUWAMOCOch], "@NinomaeInanis":[https://www.youtube.com/@NinomaeInanis], "@TakanashiKiara":[https://www.youtube.com/@TakanashiKiara], "@MoriCalliope":[https://www.youtube.com/@MoriCalliope], "@IRyS":[https://www.youtube.com/@IRyS], "@HakosBaelz":[https://www.youtube.com/@HakosBaelz] & "@OuroKronii":[https://www.youtube.com/@OuroKronii]

          This is a fan-made animation. I do not own the music or the characters. All rights belong to their respective owners. Please support the original creators!

          yipeee new video! i know theres alot of cleaning up i could've done but i was already late for when i wanted to post this because not only was i busy settling in my new place but also got sick when i first arrived. but anyways this one i really wanted to practice and not rely 100% on references on some scenes because i felt like i was only copying references 1 to 1, especially in acting and expressions i feel very bad at it. though ngl i still feel like im copying references w this one buuuuut whatever. also was itching to do actions scenes so i sneaked some there. i also couldve fixed the positions a little bit with everyone dancing cuz it looks too spacious but my laptops memory was leaking w everyones model in the scene (rip laptop). and at the end i also planned to do a proper dance for Kronii but her rig was broken so i tried to hide it instead lmao. anw thank you so much for the recent support it really motivates me to learn more and share my work w u guys!! also opening up to be a freelance animator or accepting commissions if anyones interested feel free to dm me on X or email me link in my bio!
          (post upload) some people have been mentioning it and I have came to realize that IRyS's pants somehow didn't render and she looks unclothed. But I promise you she is wearing something under there. It was my mistake for not noticing, apologies for that.

          "#hololive":[https://www.youtube.com/hashtag/hololive] "#hololiveenglish":[https://www.youtube.com/hashtag/hololiveenglish] "#gigimurin":[https://www.youtube.com/hashtag/gigimurin] "#hololiveen":[https://www.youtube.com/hashtag/hololiveen]
        EOS
      )
    end

    context "A Youtube short" do
      strategy_should_work(
        "https://www.youtube.com/shorts/GSR2ghvoTDY",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=GSR2ghvoTDY",
        profile_url: "https://www.youtube.com/@BlueSechi",
        profile_urls: %w[https://www.youtube.com/@BlueSechi https://www.youtube.com/channel/UCOvfZCGGft-KwjVh7XihUOg],
        display_name: "BlueSechi",
        username: "BlueSechi",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["bluesechi", "https://www.youtube.com/hashtag/bluesechi"],
          ["ブルーセチ", "https://www.youtube.com/hashtag/ブルーセチ"],
          ["フリーレン", "https://www.youtube.com/hashtag/フリーレン"],
        ],
        dtext_artist_commentary_title: "フリーレンやめろ!!  #bluesechi #フリーレン #ブルーセチ",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Twitter : <https://twitter.com/sechihyeo>
          Twitch : <https://twitch.tv/nunggom>
          "#bluesechi":[https://www.youtube.com/hashtag/bluesechi] "#ブルーセチ":[https://www.youtube.com/hashtag/ブルーセチ] "#フリーレン":[https://www.youtube.com/hashtag/フリーレン]
        EOS
      )
    end

    context "A Youtube video with chapters in the description" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=jNQXAC9IVRw",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=jNQXAC9IVRw",
        profile_url: "https://www.youtube.com/@jawed",
        profile_urls: %w[https://www.youtube.com/@jawed https://www.youtube.com/channel/UC4QobU6STFB0P71PMvOGN5A],
        display_name: "jawed",
        username: "jawed",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "Me at the zoo",
        # Only match the chapters, because the uploader often edits the rest of the description.
        dtext_artist_commentary_desc: /#{Regexp.escape(<<~EOS.chomp)}/,
          "00:00":[https://www.youtube.com/watch?v=jNQXAC9IVRw] Intro
          "00:05":[https://www.youtube.com/watch?v=jNQXAC9IVRw&t=5s] The cool thing
          "00:17":[https://www.youtube.com/watch?v=jNQXAC9IVRw&t=17s] End
        EOS
      )
    end

    context "A deleted or nonexistent Youtube video" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=aaaaaaaaaaa",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=aaaaaaaaaaa",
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

    context "A deleted or nonexistent community post" do
      strategy_should_work(
        "https://www.youtube.com/post/bad_id",
        image_urls: [],
        page_url: "https://www.youtube.com/post/bad_id",
        profile_url: nil,
        profile_urls: %w[],
        display_name: nil,
        username: nil,
        tag_name: nil,
        other_names: [],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A Youtube video with an English title and description that's auto-translated in other languages" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=rMzdv7al7bU",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=rMzdv7al7bU",
        profile_url: "https://www.youtube.com/@tomatoshi2",
        profile_urls: %w[https://www.youtube.com/@tomatoshi2 https://www.youtube.com/channel/UCMlwuU1RF0YYDnFlmnM_sJA],
        display_name: "Tomatoshi2",
        username: "tomatoshi2",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["cavedweller", "https://www.youtube.com/hashtag/cavedweller"],
          ["thebrokenscript", "https://www.youtube.com/hashtag/thebrokenscript"],
          ["minecraft", "https://www.youtube.com/hashtag/minecraft"],
          ["minecrafthorror", "https://www.youtube.com/hashtag/minecrafthorror"],
          ["minecraftmods", "https://www.youtube.com/hashtag/minecraftmods"],
          ["videoessay", "https://www.youtube.com/hashtag/videoessay"],
        ],
        dtext_artist_commentary_title: "Minecraft Mods Can NEVER Be Scary",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          In this video, I analyze why Minecraft horror mods have the reputation that it does. Mods like Cave Dwellers are not received positively, so I aimed to explain why that is the case. This is a combination of sandbox genre, modding, and the audience that make/play the mods.

          Tags:
          "#cavedweller":[https://www.youtube.com/hashtag/cavedweller] "#thebrokenscript":[https://www.youtube.com/hashtag/thebrokenscript] "#minecraft":[https://www.youtube.com/hashtag/minecraft] "#minecrafthorror":[https://www.youtube.com/hashtag/minecrafthorror] "#minecraftmods":[https://www.youtube.com/hashtag/minecraftmods] "#videoessay":[https://www.youtube.com/hashtag/videoessay]
        EOS
      )
    end

    context "A Youtube video with a Japanese title and description that's auto-translated in other languages" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=MeIhmwXRo30",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=MeIhmwXRo30",
        profile_url: "https://www.youtube.com/@Tripl3jp",
        profile_urls: %w[https://www.youtube.com/@Tripl3jp https://www.youtube.com/channel/UClcMHz6g52n0tmZ8QFt8uCA],
        display_name: "とりぷる / Tripl3",
        username: "Tripl3jp",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["ホロライブ", "https://www.youtube.com/hashtag/ホロライブ"],
          ["ホロライブ切り抜き", "https://www.youtube.com/hashtag/ホロライブ切り抜き"],
          ["切り抜き", "https://www.youtube.com/hashtag/切り抜き"],
          ["手描き", "https://www.youtube.com/hashtag/手描き"],
          ["hololive", "https://www.youtube.com/hashtag/hololive"],
          ["hololiveclip", "https://www.youtube.com/hashtag/hololiveclip"],
          ["clip", "https://www.youtube.com/hashtag/clip"],
          ["vtuber", "https://www.youtube.com/hashtag/vtuber"],
          ["animation", "https://www.youtube.com/hashtag/animation"],
        ],
        dtext_artist_commentary_title: "【手描き】感情ジェットコースター兎田ぺこら【ホロライブ切り抜き/兎田ぺこら】",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          👯‍♀️🥕

          ↓You can watch the English-subtitled version here!
          <https://www.youtube.com/watch?v=EpEO2bBtYds>

          ●Source
          【BIOHAZARD Re4】完全初見！はじめてのバイオハザード４やる！ぺこ！【ホロライブ/兎田ぺこら】※未成年視聴注意
          <https://www.youtube.com/watch?v=G_C-kFqxJEM&t=8883s>
          #2【BIOHAZARD Re4】完全初見！はじめてのバイオハザード４やる！ぺこ！【ホロライブ/兎田ぺこら】※未成年視聴注意
          <https://www.youtube.com/watch?v=EBou0GACkXk&t=2526s>

          ●Hololive / Vtuber
          兎田ぺこら / Usada Pekora
          <https://www.youtube.com/channel/UC1DCedRgGHBdm81E1llLhOQ>

          ●Used Music
          Monkeys Spinning Monkeys
          <https://www.youtube.com/watch?v=2eZVbrO6Z1M>
          リコーダー初級 (Recorder beginner)
          <https://www.youtube.com/watch?v=DBex2Csd74c>

          ●Used Sounds
          OtoLogic : <https://otologic.jp>

          ■My Account
          X：<https://x.com/toripuru_3>
          JP Account(とりぷる)：<https://www.youtube.com/channel/UClcMHz6g52n0tmZ8QFt8uCA>
          EN Account(Tripl3)：<https://www.youtube.com/channel/UCxDNOCU8jsyXtFWarU9mUVA>

          "#ホロライブ":[https://www.youtube.com/hashtag/ホロライブ] "#ホロライブ切り抜き":[https://www.youtube.com/hashtag/ホロライブ切り抜き] "#切り抜き":[https://www.youtube.com/hashtag/切り抜き] "#手描き":[https://www.youtube.com/hashtag/手描き] "#Hololive":[https://www.youtube.com/hashtag/hololive] "#Hololiveclip":[https://www.youtube.com/hashtag/hololiveclip] "#Clip":[https://www.youtube.com/hashtag/clip] "#Vtuber":[https://www.youtube.com/hashtag/vtuber] "#Animation":[https://www.youtube.com/hashtag/animation]
        EOS
      )
    end
    context "A Youtube video with link chips in the description" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=4Gt5hp-sQAQ",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=4Gt5hp-sQAQ",
        profile_url: "https://www.youtube.com/@macrossch2259",
        profile_urls: %w[https://www.youtube.com/@macrossch2259 https://www.youtube.com/channel/UCKeM8HXpwR0qc0RtH0GKyMg],
        display_name: "マクロス MACROSS ch",
        username: "macrossch2259",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "『劇場版マクロスΔ 絶対LIVE!!!!!!』予告／同時上映『劇場短編マクロスF 〜時の迷宮〜』“MACROSSΔ -ZETTAI LIVE!!!!!!” Trailer",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          MACROSSΔ - ZETTAI LIVE!!!!!! soars into theaters this Autumn in Japan.
          This latest teaser trailer also includes Glow in the dark, one of the new songs from the movie.

          Following 2016's MacrossΔ TV series,
          this brand-new production is the sequel to 2018's MacrossΔ the Movie: Passionate Walküre and features a new story, new animation, and new songs.

          Stay tuned for future updates.

          2021年 秋 公開 『劇場版マクロスΔ 絶対LIVE!!!!!!』 予告映像
          初公開★挿入歌 「Glow in the dark」

          2016年TVシリーズ「マクロスΔ」全26話放送を経て
          2018年公開『劇場版マクロスΔ 激情のワルキューレ』に続く最新劇場作品となる本作は
          前作のその後の世界を、新ストーリー、新作画、新曲で綴る完全新作。

          ＜公開予定＞2021年 秋 公開

          ＜公開予定劇場＞マクロス公式ポータルサイトの劇場情報ページをご確認ください
          <https://macross.jp/deltamovie2/theater/>

          ＜映画前売券＞
          ●映画鑑賞券「ムビチケカード」
          価 格：1,500円（税込）
          販売場所：劇場窓口及び、メイジャー通販サイト他
          販売期間：2021年7月9日（金）〜公開日前日

          ●デジタル映画鑑賞券「ムビチケオンライン」
          価 格：1,500円（税込）
          販売場所：ムビチケ公式サイト
          販売期間：2021年7月9日（金）〜公開日前日

          ●映画前売券付きブロマイド
          価 格：1,900円（税込）
          販売場所：※マクロス公式ポータルサイト macross.jp をご確認ください
          販売期間：
          【第1弾】マクロスΔ／マクロスF ver.（全10種類）2021年8月2日（月）昼12時〜公開日前日
          【第2弾】歌マクロス 4周年記念ver.（全10種類）2021年8月12日（木）昼12時〜公開日前日
          【第3弾】マクロスΔ／マクロスF ver.（全10種類）2021年9月18日（土）昼12時〜公開日前日
          特 典：
          「マクロスF ギャラクシーライブ 2021［リベンジ］〜まだまだふたりはこれから！
          私たちの歌を聴け！！〜」チケット先行申込用シリアルコード（先行受付日などは順次発表予定）
          ＜対象公演：2021年11月9日（火）、10日（水）@幕張メッセイベントホール＞

          詳細はマクロス公式ポータルサイト macross.jp をご確認ください

          -----
          『劇場版マクロスΔ 絶対LIVE!!!!!!』制作決定を記念して、『マクロスΔ』全26話を毎週木曜日18時より１話ずつ約1週間無料公開中
          <https://www.youtube.com/watch?v=8ENYyqwH1Zk&list=PLk_vzyPNR8nC3xXOrCMEQv4bBqTmNkpTo&index=1>

          なお、『劇場短編マクロスF 〜時の迷宮〜』制作決定を記念して、『マクロスF』全25話を毎週金曜日18時より１話ずつ約1週間無料公開
          <https://www.youtube.com/watch?v=7Q1MixyZ2eQ&list=PLk_vzyPNR8nDPKDIvZRoQKdZiw7v_I_hl&index=1>

          ■スタッフ
          ●原作：河森正治・スタジオぬえ
          ●監督：河森正治
          ●副監督：ヤマトナオミチ
          ●脚本：根元歳三
          ●キャラクター原案：実田千聖［CAPCOM］
          ●キャラクターデザイン：まじろ / 進藤優
          ●マクロスビジュアルアーティスト：天神英貴
          ●バルキリーデザイン：河森正治
          ●メカニックデザイン：稲田航

          ●音楽制作：フライングドッグ
          ●音響監督：三間雅文
          ●アニメーション制作：サテライト

          ■キャスト
          ハヤテ・インメルマン：内田 雄馬
          フレイア・ヴィオン：鈴木 みのり
          ミラージュ・ファリーナ・ジーナス：瀬戸 麻沙美

          美雲・ギンヌメール：小清水 亜美 / JUNNA（歌）
          カナメ・バッカニア：安野 希世乃
          レイナ・プラウラー：東山 奈央
          マキナ・中島：西田 望見

          ほか

          © 2021 BIGWEST／MACROSS DELTA PROJECT

          ▼マクロス公式ツイッター <https://twitter.com/macrossD>
          ▼マクロスポータルサイト <https://macross.jp>

          【マクロスΔ各話も動画配信中！】
          一覧はこちら→ <https://macross.jp/onair/>

          【マクロスTVシリーズ各1話配信中！】
          チャンネル登録はこちら！→<https://www.youtube.com/channel/UCKeM8HXpwR0qc0RtH0GKyMg>
        EOS
      )
    end
    context "A Youtube video with a bulleted list in the description" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=gSbLJRd3TPs",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=gSbLJRd3TPs",
        profile_url: "https://www.youtube.com/@달붉은-s1h",
        profile_urls: %w[https://www.youtube.com/@달붉은-s1h https://www.youtube.com/channel/UC4R4NGieVNiO6I2vYRKRlQQ],
        display_name: "달붉은",
        username: "달붉은-s1h",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "KANON | カノン 沢渡 真琴 Sawatari Makoto ALL Screentime, Lines, and Important Parts",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Finally got time to make another character tribute video, and this one was sure an emotionally harsh one to edit. I picked up Kanon this January 2021. The series as a whole has its flaws even though it was a decent emotional tragic genre anime/visual novel, another great work by Key and their writers. There are 5 heroine routes in this story, funny enough I only prefer 2 of the routes and coincidentally are the 2 writen by Jun Maeda himself, Makoto's and Mai's. Makoto's story and character stood out the most and had the most feel impact compared to the rest in my opinion. To me, it was the best of the 5, and to have her story first in the anime was questionable, making the continuation of watching Kanon and the other 4 felt less and less impactful.

          Reasons Makoto was the best in Kanon for me:

          * Once again, another ball of energy
          * Animal spirit "reincarnated"?
          * Interesting background, story, and mythical, real enough to believe in this superstition
          * Best part, fits my genre for a good sad story, when you start off with a bright and cheerful character and slowly deteriorate until eventual "death", slow and dragged out pain, instead of snapping a finger and it's gone.
          * Couple of moments felt that was like no other 367 anime I watched ever given me.
          * The only one in the end who is not "physically" there, just feel like she deserved better.

          Have to thank Maeda-san, Key, and KyoAni (2006), for re-adapting this story and Sawatari Makoto.
          Also have to thank the artist for the thumbnail image for sort of illustrated an alternative ending that could have happened in a parallel universe of Kanon, Makoto achieving the happiness she deserved.
          Thumbnail art credits:
          <https://skeb.jp/@ZEN_KAMURO>
          <https://twitter.com/ZEN_KAMURO>
          <https://www.pixiv.net/en/users/26160>

          Disclaimer: I do not own the copyrights to the "image", "video clips", or the "music" in the video. No copyright infringement intended.
          Copyright: Be aware this channel is NOT for monetization purpose. All images, video clips and music belongs to the original creators.
          Copyright @ Kyoto Animation, Visual Arts Japan, Key, Jun Maeda.
          I believe all content used falls under the remits of Fair Use, but if any content owners would like to dispute this I will not hesitate to immediately remove said content. It is not my intent to in any way infringe on their content ownership. If you happen to find your art or images in the video please let me know and I will be glad to credit you.
        EOS
      )
    end

    context "A Youtube video with a truncated Youtube URL in the description" do
      strategy_should_work(
        "https://www.youtube.com/watch?v=FpNviI71ki4",
        image_urls: [],
        page_url: "https://www.youtube.com/watch?v=FpNviI71ki4",
        profile_url: "https://www.youtube.com/@tatiana_tufanova",
        profile_urls: %w[https://www.youtube.com/@tatiana_tufanova https://www.youtube.com/channel/UCfOpDa_weWApwzAu64px2OQ],
        display_name: "Tatiana Tufánova",
        username: "tatiana_tufanova",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "Angels - Undertale MAP [ PART 15 ]",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Part 15: Having killed Toriel Chara meets Sans.

          This part was done back in October 2016. I was invited, but I feel like I was forgotten to be added, because I'm not in :'/
          But still I decided to share it with you.
          This part was made exactly how it was in the game - I even rewatched it for special :'DDD
          Enjoyed very much to draw all these trees and nature x'''d

          And yeah, I'm the artist who drew this Undertale pic:
          <http://fav.me/d9yjo35>
          Just thought you could recognize me because of it.
          Really appreciate all your favs and comments there ;w;

          Hope you like it!

          -----------------------------------------------------
          "Angels" MAP link : <https://www.youtube.com/watch?v=f_8MVrf6Q_E>

          ♦ Artwork: Hetiru (<http://hetiru.deviantart.com>).
          ♦ Video edit : Olga Butorina (<https://www.youtube.com/channel/UCZXAioTnwmFupgk1owYmfdA>).
          ♦ Time: 4-5 days
          ♦ Program: Paint Tool SAI, Adobe Photoshop CS6, Sony Vegas 11.0
          ♦ Music: Vicetone feat. Kat Nestel – Angels
        EOS
      )
    end
  end
end
