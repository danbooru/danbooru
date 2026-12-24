require "test_helper"

module Source::Tests::Extractor
  class VkExtractorTest < ActiveSupport::ExtractorTestCase
    context "An /impg/ sample image URL" do
      strategy_should_work(
        "https://sun9-69.userapi.com/impg/VJBWV0vYZJLRhFBkQxaVtVo9_givXP6BycJJow/RBoOQ0nHMNc.jpg?size=1200x1600&quality=96&sign=73e562b2f74629cba714f7a348d0e815&type=album",
        image_urls: %w[https://pp.userapi.com/VJBWV0vYZJLRhFBkQxaVtVo9_givXP6BycJJow/RBoOQ0nHMNc.jpg],
        media_files: [{ file_size: 885_368 }],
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

    context "An /impf/ sample image URL" do
      strategy_should_work(
        "https://sun9-20.userapi.com/impf/c836729/v836729326/1f25a/N3g5QzPZBbM.jpg?size=800x800&quality=96&sign=06bcfc21a2980b0ff1f59129a25c0ceb&type=album",
        image_urls: %w[https://pp.userapi.com/c836729/v836729326/1f25a/N3g5QzPZBbM.jpg],
        media_files: [{ file_size: 161_573 }],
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

    context "An image URL with a referer" do
      strategy_should_work(
        "https://sun9-5.userapi.com/c855416/v855416689/142081/zu0CJ7Su5KY.jpg",
        referer: "https://vk.com/sgips?z=photo-111670353_457285023%2Fwall-111670353_64279",
        image_urls: %w[https://pp.userapi.com/c855416/v855416689/142081/zu0CJ7Su5KY.jpg],
        media_files: [{ file_size: 288_978 }],
        page_url: "https://vk.com/?z=photo-111670353_457285023/wall-111670353_64279",
        profile_url: "https://vk.com/sgips",
        username: "sgips",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        profile_urls: %w[https://vk.com/sgips],
        display_name: "Секретный гараж | Параллельный СССР",
      )
    end

    context "A full image URL" do
      strategy_should_work(
        "https://sun9-5.userapi.com/c855416/v855416689/142081/zu0CJ7Su5KY.jpg",
        image_urls: %w[https://pp.userapi.com/c855416/v855416689/142081/zu0CJ7Su5KY.jpg],
        media_files: [{ file_size: 288_978 }],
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

    context "A pp.userapi.com full image URL" do
      strategy_should_work(
        "https://pp.userapi.com/c836729/v836729326/1f25a/N3g5QzPZBbM.jpg",
        image_urls: %w[https://pp.userapi.com/c836729/v836729326/1f25a/N3g5QzPZBbM.jpg],
        media_files: [{ file_size: 161_573 }],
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

    context "A document post" do
      strategy_should_work(
        "https://vk.com/doc495199190_630536868",
        image_urls: [%r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/Strakh_Pakhnet_Lyubovyu.png\?cs=\d+x\d+}],
        media_files: [{ file_size: 1_437_077 }],
        page_url: "https://vk.com/doc495199190_630536868", # XXX wrong?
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

    context "A wall post with multiple images" do
      strategy_should_work(
        "https://m.vk.com/wall-221992613_185",
        image_urls: [
          "https://sun9-47.userapi.com/s/v1/ig2/7Qp40hi1mNWSwPoG7ub3Mlb2WjPTAnqrTj1Jv2nQa6XF287_as8YhmWEapnLNLESMa8UxEPoLissjs5PjtZckKAMMOOrvQ.jpg?quality=95&as=32x47,48x70,72x105,108x158,160x233,240x350,360x525,480x700,540x788,640x933,720x1050,1080x1575,1280x1867,1440x2100,1686x2459&from=bu&u=aDHXTT3zX8Rik4mXGh8Xo1jnjn2_8bTSzcLbplu5VEA&cs=99999x99999",
          "https://sun9-48.userapi.com/s/v1/ig2/WbYxb8xBXg5sSDBKptWdIOvYhsn73D5FPbf4grXSzvNWf-3zNWN0onqBas7ro-rrtByxLUqIq08Xt5AulWUQ1KXD.jpg?quality=95&as=32x47,48x70,72x105,108x158,160x233,240x350,360x525,480x700,540x788,640x933,720x1050,1080x1575,1280x1867,1440x2100,1686x2459&from=bu&u=L81UdDN8i_7oTTNJJInphJ7maCRmTY3lER6oYGBP2GY&cs=99999x99999",
        ],
        media_files: [
          { file_size: 857_665 },
          { file_size: 874_676 },
        ],
        page_url: "https://vk.com/wall-221992613_185",
        profile_url: "https://vk.com/tarry221992613",
        profile_urls: %w[https://vk.com/tarry221992613 https://vk.com/wall-221992613],
        display_name: "Tarry | Live2d artist",
        username: "tarry221992613",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Покидайте свои любимые песни. Хочу свой плейлист пополнить 🙏🙏

          А ещё я заболела... и скорее всего несколько недель не будет новых рисунков (*꒦ິ꒳꒦ີ)
        EOS
      )
    end

    context "A wall post with an old photo that doesn't have any dimensions listed" do
      strategy_should_work(
        "https://vk.com/wall-1_3656",
        image_urls: %w[https://pp.userapi.com/c9360/u51376455/115309899/y_26bc5e21.jpg],
        media_files: [{ file_size: 138_944 }],
        page_url: "https://vk.com/wall-1_3656",
        profile_url: "https://vk.com/vikikikikiksi",
        profile_urls: %w[https://vk.com/vikikikikiksi https://vk.com/wall-1],
        display_name: "Viktoria Kagirova",
        username: "vikikikikiksi",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Вы хотите нарисовать такой же узор?",
      )
    end

    context "A wall post with tags" do
      strategy_should_work(
        "https://vk.com/enigmasblog?w=wall-185765571_2635",
        image_urls: ["https://sun9-67.userapi.com/s/v1/ig2/2bfqOyalrQo5KGfHMQNlm28QfcafvkWRTg_L-vMwC2oLHiGVuKlhfzsqcqwt-TMmIeHxhhLS0P1UV0BxIzfmsL5tSB5olA.jpg?quality=95&as=32x32,48x48,72x72,108x108,160x160,240x240,360x360,480x480,540x540,640x640,720x720,1080x1080,1280x1280,1440x1440,2048x2048&from=bu&u=KDOEPWOQdTUwgIllD7GZK0irrqdz3PvGEfNigGdFq6E&cs=99999x99999"],
        media_files: [{ file_size: 128_227 }],
        page_url: "https://vk.com/wall-185765571_2635",
        profile_url: "https://vk.com/enigmasblog",
        profile_urls: %w[https://vk.com/enigmasblog https://vk.com/wall-185765571],
        display_name: "- Resident Σnigma -",
        username: "enigmasblog",
        tag_name: "enigmasblog",
        other_names: ["- Resident Σnigma -", "enigmasblog"],
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Fullart", "https://vk.com/enigmasblog/Fullart"],
          ["Pixelart", "https://vk.com/feed?section=search&q=%23Pixelart"],
          ["Hokuto_no_ken", "https://vk.com/feed?section=search&q=%23Hokuto_no_ken"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Забыл поделиться этим до первого апреля, лол.

          "#Fullart@enigmasblog":[https://vk.com/enigmasblog/Fullart]
          "#Pixelart":[https://vk.com/feed?section=search&q=%23Pixelart]
          "#Hokuto_no_ken":[https://vk.com/feed?section=search&q=%23Hokuto_no_ken]
        EOS
      )
    end

    context "A wall post with an outgoing link to an external site in the commentary" do
      strategy_should_work(
        "https://m.vk.com/wall-165878884_230",
        image_urls: ["https://sun9-37.userapi.com/s/v1/ig1/oHnTgGya6NYZ7MlGvB51NqqcGqv7t1sWonVi8MZK6fNa18wafx1zuqiupp7n9IWAsrDF29tWeG4HFA.jpg?quality=96&as=32x43,48x64,72x96,108x144,160x213,240x320,360x480,480x640,540x720,640x853,720x960,768x1024&from=bu&u=XydNRAYlEWlKDXIwHmADT3xKPLEjndCOK-H5gQxyRRs&cs=99999x99999"],
        media_files: [{ file_size: 238_048 }],
        page_url: "https://vk.com/wall-165878884_230",
        profile_url: "https://vk.com/prearts",
        profile_urls: %w[https://vk.com/prearts https://vk.com/wall-165878884],
        display_name: "Фан-арты «Pretty Series»",
        username: "prearts",
        tag_name: "prearts",
        other_names: ["Фан-арты «Pretty Series»", "prearts"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Автор работы: KiraTwins
          <https://goo.gl/rqpZFN>
        EOS
      )
    end

    context "A wall post that isn't public (has blurred images)" do
      strategy_should_work(
        "https://vk.com/wall194141788_4201",
        image_urls: ["https://sun9-87.userapi.com/s/v1/ig2/958j8JRghMrRz-SgbZzGYQI9I5fzigbs3ttbPLK-lZ_73yh24QAGZeeH3YY8QxSN0lweeHcc6Vi7Njta-TCdgOqVte6j2A.jpg?quality=95&as=32x24,48x36,72x54,108x81,160x120,240x180,360x270,480x360,540x405,640x480,720x540,1080x810,1100x825&from=bu&u=8sXHBBHL8A08n3jRjL_M5Ug_I2pLaCD7ag_3O_12rQQ&cs=99999x99999"],
        media_files: [{ file_size: 281_015 }],
        page_url: "https://vk.com/wall194141788_4201",
        profile_url: "https://vk.com/id194141788",
        profile_urls: %w[https://vk.com/id194141788 https://vk.com/wall194141788],
        display_name: "Andrey Tkachenko",
        username: "id194141788",
        tag_name: "id194141788",
        other_names: ["Andrey Tkachenko", "id194141788"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Таинственный гость.
        EOS
      )
    end

    # XXX Doesn't get the song.
    context "A wall post with an attached song" do
      strategy_should_work(
        "https://vk.com/wall-143305139_11128",
        image_urls: ["https://sun9-69.userapi.com/s/v1/ig2/rD4Lkm4MZOAog-wxnn5i-hUzv8GbXbs97CBFuVA-49rVqwVMPArcifwvXjRgURKWVHeIyA7SSo5GmMwdQVNG4dAL.jpg?quality=96&as=32x43,48x64,72x96,108x144,160x213,240x320,360x480,480x640,540x720,640x853,720x960,1080x1440,1200x1600&from=bu&u=ehimJvQEmpEU84lkYjyh6HZdSGkUTJxwxq3aZw_ZIk4&cs=99999x99999"],
        media_files: [{ file_size: 885_368 }],
        page_url: "https://vk.com/wall-143305139_11128",
        profile_url: "https://vk.com/zuomerika",
        profile_urls: %w[https://vk.com/zuomerika https://vk.com/wall-143305139],
        display_name: "◈Сансей / Zuomerika",
        username: "zuomerika",
        tag_name: "zuomerika",
        other_names: ["◈Сансей / Zuomerika", "zuomerika"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "гриб.",
      )
    end

    # For reposts we intentionally don't include the images or commentary belonging to the other post.
    context "A wall post that is a repost of another post" do
      strategy_should_work(
        "https://vk.com/wall-111670353_64467",
        image_urls: [],
        media_files: [],
        page_url: "https://vk.com/wall-111670353_64467",
        profile_url: "https://vk.com/sgips",
        profile_urls: %w[https://vk.com/sgips https://vk.com/wall-111670353],
        display_name: "Секретный гараж | Параллельный СССР",
        username: "sgips",
        tag_name: "sgips",
        other_names: ["Секретный гараж | Параллельный СССР", "sgips"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    # No media_files because the attached doc files return 404.
    context "A wall post with multiple attached doc files" do
      strategy_should_work(
        "https://vk.com/raw_files_raw?w=wall-184253008_27",
        image_urls: [
          "https://sun9-64.userapi.com/s/v1/ig2/7n-MA8E66p5tGiti0mY4qd4TyHXgiRh_e7-tShc2YIy1MfHaQiBLbCdqDV3VkBhNxkaEv0KvpjIeYJIAwErkHThX.jpg?quality=96&as=32x21,48x32,72x48,108x72,160x107,240x160,360x240,480x320,540x360,640x427,720x481,1080x721,1280x854,1440x961,2560x1709&from=bu&u=6q7YFd9_8LCcFNzhpsjAoI__QvxN-Hh3vsrGsbxlo6s&cs=99999x99999",
          "https://sun9-7.userapi.com/s/v1/ig2/0cwuf4LByfg3IRVCt5oFpBmCtCt0QvxJgSwLAW4f6J3FHECfeSIQNI6ClT3SELCPFuy_STR4k_Qr0_vZ9hsnnqFl.jpg?quality=96&as=32x48,48x72,72x108,108x162,160x240,240x359,360x539,480x719,540x809,640x959,720x1078,1080x1618,1280x1917,1440x2157,1442x2160&from=bu&u=WQkZvFXwsmA4_EF2pC_3WuzVAqIBTMa_X9czA_P7G64&cs=99999x99999",
          "https://sun9-6.userapi.com/s/v1/ig2/EQEIHROM2XTxHiamvNb4nGg3K8qC__LJoZAsfo-5znvcid8mnAEQpRsCl5fQEgDJgwP31Nxp-G7-i0sdmbYspmY6.jpg?quality=96&as=32x48,48x72,72x108,108x162,160x240,240x359,360x539,480x719,540x809,640x959,720x1078,1080x1618,1280x1917,1440x2157,1442x2160&from=bu&u=DQciVKKdxBYeiyEs9p1Bz6OP3mrQXwX7fT5HH8X_vDs&cs=99999x99999",
          "https://sun9-87.userapi.com/s/v1/ig2/33LjamIRc9z3-3xvMwwTotLnopkZRPSr2W47CKxTg1hoiOJVtpp-10bbQto6cN6MJjRjiwGbgCd2zJZz0sJwsPuK.jpg?quality=96&as=32x21,48x32,72x48,108x72,160x107,240x160,360x240,480x320,540x360,640x427,720x481,1080x721,1280x854,1440x961,2560x1709&from=bu&u=gIRAgON3bOK7ZHISrq-eNPOGH32GLbvghuDqtiGKcOE&cs=99999x99999",
          "https://sun9-6.userapi.com/s/v1/ig2/j_mBUyEfkK7stxtsatUSKi6EjkQv3J70k9gia3pqqOmXS3-GQppn6-uvPsPk6YON401b93DYjTNHZCD8imC6a2mKYeC1Bw.jpg?quality=96&as=32x20,48x31,72x46,108x69,160x102,240x153,360x230,480x306,540x345,640x408,720x460,1080x689,1280x817,1440x919,2560x1634&from=bu&u=gvQOOFiIoeHed5Fxq_ihUhqE9D6gTl0u2ta-_iW2GKw&cs=99999x99999",
          %r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/Sasha03811.nef\?cs=\d+x\d+},
          %r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/Sasha03842.nef\?cs=\d+x\d+},
          %r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/Sasha03843.nef\?cs=\d+x\d+},
          %r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/Sasha03853.nef\?cs=\d+x\d+},
          %r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/Sasha03869.nef\?cs=\d+x\d+},
        ],
        page_url: "https://vk.com/wall-184253008_27",
        profile_url: "https://vk.com/raw_files_raw",
        profile_urls: %w[https://vk.com/raw_files_raw https://vk.com/wall-184253008],
        display_name: "Raw bank | РАВ БАНК",
        username: "raw_files_raw",
        tag_name: "raw_files_raw",
        other_names: ["Raw bank | РАВ БАНК", "raw_files_raw"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Ph: Александр Волков
          Инстаграм <https://instagram.com/alexsandr_volkow>
        EOS
      )
    end

    # No media_files because the attached doc files return 404.
    context "A wall post with images and an attached doc file" do
      strategy_should_work(
        "https://vk.com/kamoen?w=wall-61570093_6129",
        image_urls: [
          "https://sun9-52.userapi.com/s/v1/ig2/ipGghE_lbxAw1ySoSTFGsKwB2IawDuydywbnbARlA-A9fZ4iM5yXKBHP5VELN4rXnDS2UMzR-P56QqurdHASuU7Ku4aRJA.jpg?quality=96&as=32x22,48x32,72x49,108x73,160x108,240x162,360x244,480x325,540x365,640x433,720x487,872x590&from=bu&u=RCyQJbu3EJd8ly29zIQNubaE6qeBZiMbDsf47d09QE4&cs=99999x99999",
          "https://sun9-77.userapi.com/s/v1/ig2/1VzKDTXy5Nm73M_HU3eDqHjsdf91RE-V_InXz5vQHprOtwLmi8ect750fJ5vdsvSxalnZOKSkelFCQXEm4YEJeajNUWz5g.jpg?quality=96&as=32x18,48x27,72x40,108x61,160x90,240x135,360x202,480x270,540x304,640x360,720x405,1080x607,1280x720,1440x810,1920x1080&from=bu&u=VkNAnIFlJjv6fLvV2GkV8tzz2vAfiigZCZUMh3u7UEk&cs=99999x99999",
          %r{https://psv4.userapi.com/s/v1/d/[A-Za-z0-9_-]+/document.gif\?cs=\d+x\d+},
        ],
        page_url: "https://vk.com/wall-61570093_6129",
        profile_url: "https://vk.com/kamoen",
        profile_urls: %w[https://vk.com/kamoen https://vk.com/wall-61570093],
        display_name: "ω MioMio ω",
        username: "kamoen",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Скетч", "https://vk.com/feed?section=search&q=%23Скетч"],
          ["ResidentEvil", "https://vk.com/feed?section=search&q=%23ResidentEvil"],
          ["LadyDimitrescu", "https://vk.com/feed?section=search&q=%23LadyDimitrescu"],
        ],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "#Скетч":[https://vk.com/feed?section=search&q=%23Скетч] "#ResidentEvil":[https://vk.com/feed?section=search&q=%23ResidentEvil] "#LadyDimitrescu":[https://vk.com/feed?section=search&q=%23LadyDimitrescu]
          Я правда не фанат Resident Evil, да и с фендомом плохо знакома, но я не могла пройти мимо таких шикарных дам. ( ͡° ͜ʖ ͡°)
          Леди Димитреску и ее "дочери".

          P.S: Извиняюсь за свое долгое отсутствие. Была занята. ><
        EOS
      )
    end

    context "A photo post" do
      strategy_should_work(
        "https://vk.com/photo-111670353_456283040",
        image_urls: ["https://sun9-50.userapi.com/s/v1/ig1/yuyVcW9tBo56TUNqIoQnGCuKH_QDL-8iEZ9HhqHSTyEKwXt6NPvlq6xsuUYZKQy1i3LC_Vwb.jpg?quality=96&as=32x25,48x38,72x57,108x85,160x127,240x190,360x285,480x380,540x427,640x506,720x569,1080x854&from=bu&cs=99999x99999"],
        media_files: [{ file_size: 309_615 }],
        page_url: "https://vk.com/photo-111670353_456283040",
        profile_url: "https://vk.com/sgips",
        profile_urls: %w[https://vk.com/sgips],
        display_name: "Секретный гараж | Параллельный СССР",
        username: "sgips",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A photo in a comment on a wall post (mobile version)" do
      strategy_should_work(
        "https://m.vk.com/photo-143305139_457245182?list=wall-143305139_11133",
        image_urls: ["https://sun9-82.userapi.com/s/v1/ig2/AFxC0mg2RFaJNkKI-2SZI0MRJh7j3LPA3IxwyR3NWjv7c-ORpcoUAqPIRM-q1agdATTZAQDhKWosNajAOieOQG5O.jpg?quality=96&as=32x25,48x38,72x56,108x85,160x126,240x188,360x282,480x377,540x424,640x502,720x565,1080x847,1280x1004,1440x1130,1491x1170&from=bu&cs=99999x99999"],
        media_files: [{ file_size: 268_873 }],
        page_url: "https://vk.com/?z=photo-143305139_457245182/wall-143305139_11133",
        profile_url: "https://vk.com/thekilluuu",
        profile_urls: %w[https://vk.com/thekilluuu],
        display_name: "Fyodor Bestuzhev",
        username: "thekilluuu",
        tag_name: "thekilluuu",
        other_names: ["Fyodor Bestuzhev", "thekilluuu"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A photo in a comment on a wall post (desktop version)" do
      strategy_should_work(
        "https://vk.com/wall-143305139_11128?z=photo-143305139_457245182%2Fwall-143305139_11133",
        image_urls: ["https://sun9-82.userapi.com/s/v1/ig2/AFxC0mg2RFaJNkKI-2SZI0MRJh7j3LPA3IxwyR3NWjv7c-ORpcoUAqPIRM-q1agdATTZAQDhKWosNajAOieOQG5O.jpg?quality=96&as=32x25,48x38,72x56,108x85,160x126,240x188,360x282,480x377,540x424,640x502,720x565,1080x847,1280x1004,1440x1130,1491x1170&from=bu&cs=99999x99999"],
        media_files: [{ file_size: 268_873 }],
        page_url: "https://vk.com/?z=photo-143305139_457245182/wall-143305139_11133",
        profile_url: "https://vk.com/thekilluuu",
        profile_urls: %w[https://vk.com/thekilluuu],
        display_name: "Fyodor Bestuzhev",
        username: "thekilluuu",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A deleted wall post" do
      strategy_should_work(
        "https://vk.com/wall-191516762_2283",
        image_urls: [],
        media_files: [],
        page_url: "https://vk.com/wall-191516762_2283",
        profile_url: "https://vk.com/cloppppi",
        profile_urls: %w[https://vk.com/cloppppi https://vk.com/wall-191516762],
        display_name: "cloospi (архив)",
        username: "cloppppi",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Post deleted",
      )
    end

    context "A nonexistent wall post" do
      strategy_should_work(
        "https://vk.com/wall-999999999999_9999999999",
        image_urls: [],
        page_url: "https://vk.com/wall-999999999999_9999999999",
        profile_url: nil,
        profile_urls: %w[https://vk.com/wall-999999999999],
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

    context "A nonexistent photo post" do
      strategy_should_work(
        "https://vk.com/photo-999999999999_9999999999",
        image_urls: [],
        page_url: "https://vk.com/photo-999999999999_9999999999",
        profile_url: nil,
        profile_urls: [],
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
  end
end
