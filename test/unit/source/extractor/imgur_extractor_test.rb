require "test_helper"

module Source::Tests::Extractor
  class ImgurExtractorTest < ActiveSupport::ExtractorTestCase
    context "A direct image URL" do
      strategy_should_work(
        "https://i.imgur.com/AOeREEF.png",
        image_urls: %w[
          https://i.imgur.com/AOeREEF.png
        ],
        page_url: "https://imgur.com/AOeREEF",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Karl franz.",
        tags: [],
        media_files: [{ file_size: 1_360_409 }],
      )
    end

    context "A `imgur.com/$file.$ext` URL" do
      strategy_should_work(
        "https://imgur.com/AOeREEF.png",
        image_urls: %w[
          https://i.imgur.com/AOeREEF.png
        ],
        page_url: "https://imgur.com/AOeREEF",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Karl franz.",
        tags: [],
        media_files: [{ file_size: 1_360_409 }],
      )
    end

    context "A 7-character sample image URL" do
      strategy_should_work(
        "https://i.imgur.com/AOeREEFl.png",
        image_urls: %w[
          https://i.imgur.com/AOeREEF.png
        ],
        page_url: "https://imgur.com/AOeREEF",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Karl franz.",
        tags: [],
        media_files: [{ file_size: 1_360_409 }],
      )
    end

    context "A 5-character sample image URL" do
      strategy_should_work(
        "https://i.imgur.com/kJ2FLm.jpg",
        image_urls: %w[
          https://i.imgur.com/kJ2FL.jpg
        ],
        page_url: "https://imgur.com/kJ2FL",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "Bow Dash",
        dtext_artist_commentary_title: "Bow Dash",
        dtext_artist_commentary_desc: "",
        tags: [],
        media_files: [{ file_size: 106_895 }],
      )
    end

    context "An image page URL" do
      strategy_should_work(
        "https://imgur.com/AOeREEF",
        image_urls: %w[
          https://i.imgur.com/AOeREEF.png
        ],
        media_files: [{ file_size: 1_360_409 }],
        page_url: "https://imgur.com/AOeREEF",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Karl franz.",
        tags: [],
      )
    end

    context "A direct image URL with album referer" do
      strategy_should_work(
        "https://i.imgur.com/AOeREEF.png",
        referer: "https://imgur.com/a/0BDNq",
        image_urls: %w[
          https://i.imgur.com/AOeREEF.png
        ],
        media_files: [{ file_size: 1_360_409 }],
        page_url: "https://imgur.com/a/0BDNq",
        profile_url: "https://imgur.com/user/naugrim2875",
        profile_urls: %w[https://imgur.com/user/naugrim2875],
        display_name: nil,
        username: "naugrim2875",
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "Random warhammer stuff.",
        dtext_artist_commentary_title: "Random warhammer stuff.",
        dtext_artist_commentary_desc: "",
        tags: %w[inktober warhammer anime drawings art],
      )
    end

    context "An album URL" do
      strategy_should_work(
        "https://imgur.com/a/0BDNq",
        image_urls: %w[
          https://i.imgur.com/AOeREEF.png
          https://i.imgur.com/CAUL554.png
          https://i.imgur.com/aVy85Wc.jpeg
          https://i.imgur.com/hEtFhQs.jpeg
        ],
        media_files: [
          { file_size: 1_360_409 },
          { file_size: 1_466_936 },
          { file_size: 392_710 },
          { file_size: 1_977_579 },
        ],
        page_url: "https://imgur.com/a/0BDNq",
        profile_url: "https://imgur.com/user/naugrim2875",
        profile_urls: %w[https://imgur.com/user/naugrim2875],
        display_name: nil,
        username: "naugrim2875",
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "Random warhammer stuff.",
        dtext_artist_commentary_title: "Random warhammer stuff.",
        dtext_artist_commentary_desc: "",
        tags: %w[inktober warhammer anime drawings art],
      )
    end

    context "A gallery URL with slug" do
      strategy_should_work(
        "https://imgur.com/gallery/i-would-be-villain-jessie-from-pok-mon-i-would-be-villain-jessie-from-pok-mon-g0ua0kg#/t/anime",
        image_urls: %w[
          https://i.imgur.com/nXIaBfY.png
          https://i.imgur.com/1J55j4t.jpeg
          https://i.imgur.com/efWu3Rj.jpeg
          https://i.imgur.com/ULYuSjL.png
        ],
        media_files: [
          { file_size: 620_472 },
          { file_size: 41_844 },
          { file_size: 92_214 },
          { file_size: 538_315 },
        ],
        page_url: "https://imgur.com/a/g0ua0kg",
        profile_url: "https://imgur.com/user/Waifuhunter34",
        profile_urls: %w[https://imgur.com/user/Waifuhunter34],
        display_name: nil,
        username: "Waifuhunter34",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["waifu", "https://imgur.com/t/waifu"],
          ["anime", "https://imgur.com/t/anime"],
          ["pokemon", "https://imgur.com/t/pokemon"],
          ["anime_girl", "https://imgur.com/t/anime_girl"],
          ["pokemon_fan_art", "https://imgur.com/t/pokemon_fan_art"],
        ],
        dtext_artist_commentary_title: "I would be a villain for Jessie from Pokémon",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A .gifv URL" do
      strategy_should_work(
        "https://i.imgur.com/Kp9TdlX.gifv",
        image_urls: %w[
          https://i.imgur.com/Kp9TdlX.gif
        ],
        page_url: "https://imgur.com/Kp9TdlX",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        tags: [],
        media_files: [{ file_size: 3_818_049 }],
      )
    end

    context "A .mp4 sample of a .gif image" do
      strategy_should_work(
        "https://i.imgur.com/Kp9TdlX.mp4",
        image_urls: %w[
          https://i.imgur.com/Kp9TdlX.gif
        ],
        page_url: "https://imgur.com/Kp9TdlX",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        tags: [],
        media_files: [{ file_size: 3_818_049 }],
      )
    end

    context "A .mp4 URL of a video" do
      strategy_should_work(
        "https://i.imgur.com/jxBXAMC.mp4",
        image_urls: %w[https://i.imgur.com/jxBXAMC.mp4],
        media_files: [{ file_size: 17_456_100 }],
        page_url: "https://imgur.com/jxBXAMC",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "Fahaka puffer feeding",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A hidden (unlisted) album" do
      strategy_should_work(
        "https://imgur.com/a/2tWSH1c",
        image_urls: %w[https://i.imgur.com/Kp9TdlX.gif],
        media_files: [{ file_size: 3_818_049 }],
        page_url: "https://imgur.com/a/2tWSH1c",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        tags: [],
      )
    end

    context "A new anonymous album" do
      strategy_should_work(
        "https://imgur.com/a/ngrBZUg",
        image_urls: %w[
          https://i.imgur.com/E8CE6BM.jpeg
          https://i.imgur.com/FN1DRIe.png
          https://i.imgur.com/MdCdHkV.png
        ],
        media_files: [
          { file_size: 266_703 },
          { file_size: 2_615 },
          { file_size: 200_891 },
        ],
        page_url: "https://imgur.com/a/ngrBZUg",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "FuwaMoco reaction faces",
        dtext_artist_commentary_title: "FuwaMoco reaction faces",
        dtext_artist_commentary_desc: "",
        tags: [],
      )
    end

    context "A malformed i.imgur.com image URL" do
      strategy_should_work(
        "https://i.imgur.com/abc.jpg",
        image_urls: %w[https://i.imgur.com/abc.jpg],
        media_files: [{ file_size: 6_675 }],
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

    context "A nonexistent album" do
      strategy_should_work(
        "https://imgur.com/a/zzzzzzz",
        image_urls: [],
        page_url: "https://imgur.com/a/zzzzzzz",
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
  end
end
