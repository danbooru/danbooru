require "test_helper"

module Source::Tests::Extractor
  class FuraffinityExtractorTest < ActiveSupport::ExtractorTestCase
    setup { skip "Furaffinity credentials not configured" unless Source::Extractor::Furaffinity.enabled? }

    context "A furaffinity post" do
      strategy_should_work(
        "https://www.furaffinity.net/view/46821705/",
        image_urls: ["https://d.furaffinity.net/art/iwbitu/1650222955/1650222955.iwbitu_yubi.jpg"],
        profile_url: "https://www.furaffinity.net/user/iwbitu",
        profile_urls: %w[https://www.furaffinity.net/user/iwbitu],
        page_url: "https://www.furaffinity.net/view/46821705",
        display_name: "iwbitu",
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "Yubi",
        artist_commentary_desc: /little gift doodle for/,
        dtext_artist_commentary_title: "Yubi",
      )
    end

    context "A furaffinity image" do
      strategy_should_work(
        "https://d.furaffinity.net/art/iwbitu/1650222955/1650222955.iwbitu_yubi.jpg",
        image_urls: ["https://d.furaffinity.net/art/iwbitu/1650222955/1650222955.iwbitu_yubi.jpg"],
        profile_url: "https://www.furaffinity.net/user/iwbitu",
        profile_urls: %w[https://www.furaffinity.net/user/iwbitu],
        display_name: nil,
        username: "iwbitu",
        published_at: nil,
        updated_at: nil,
        page_url: nil,
        artist_commentary_title: nil,
        dtext_artist_commentary_title: "",
      )
    end

    context "A furaffinity thumbnail" do
      strategy_should_work(
        "https://t.furaffinity.net/46821705@800-1650222955.jpg",
        image_urls: ["https://d.furaffinity.net/art/iwbitu/1650222955/1650222955.iwbitu_yubi.jpg"],
        page_url: "https://www.furaffinity.net/view/46821705",
        profile_url: "https://www.furaffinity.net/user/iwbitu",
        profile_urls: %w[https://www.furaffinity.net/user/iwbitu],
        display_name: "iwbitu",
        username: nil,
        published_at: nil,
        updated_at: nil,
        dtext_artist_commentary_title: "Yubi",
      )
    end

    context "An adult age-restricted furaffinity post" do
      strategy_should_work(
        "https://www.furaffinity.net/view/46590097/",
        image_urls: ["https://d.furaffinity.net/art/iwbitu/1648803766/1648803766.iwbitu_nyopu_tori.jpg"],
        profile_url: "https://www.furaffinity.net/user/iwbitu",
        profile_urls: %w[https://www.furaffinity.net/user/iwbitu],
        page_url: "https://www.furaffinity.net/view/46590097",
        display_name: "iwbitu",
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        artist_commentary_title: "Nyopu and Tori",
        artist_commentary_desc: /UwU/,
        dtext_artist_commentary_title: "Nyopu and Tori",
      )
    end

    context "A deleted or non-existing furaffinity post" do
      strategy_should_work("https://www.furaffinity.net/view/3404111", deleted: true, profile_url: nil)
    end

    context "A furaffinity post with non-ascii image url" do
      strategy_should_work(
        "https://www.furaffinity.net/view/20762907/",
        image_urls: ["https://d.furaffinity.net/art/fhedge/1470365580/1470365580.fhedge_ミストランサーまとめアートボード_1.jpg"],
        published_at: nil,
        updated_at: nil,
      )
    end

    context "A furaffinity post with relative URLs in the commentary" do
      strategy_should_work(
        "https://www.furaffinity.net/view/24228367",
        image_urls: ["https://d.furaffinity.net/art/mazen234/1500679554/1500679554.mazen234_foxgirl.png"],
        display_name: "mazen234",
        username: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "Miko Sleeping at the beach~",
        dtext_artist_commentary_title: "Miko Sleeping at the beach~",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Mikey went to get some things from the shop, so Miko probably took some time to herself to rest! Not saying Mikey might be a handful sometimes :P

          Glad you loved this piece, Sheep! ^_^

          Miko @ The Lovely "silentsheep SilentSheep":[https://www.furaffinity.net/user/silentsheep]

          Art @ CuteSexyRoButts from DeviantArt
        EOS
      )
    end
  end
end
