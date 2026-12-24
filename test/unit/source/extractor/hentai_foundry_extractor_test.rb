require "test_helper"

module Source::Tests::Extractor
  class HentaiFoundryExtractorTest < ActiveSupport::ExtractorTestCase
    context "A hentai-foundry post" do
      strategy_should_work(
        "https://www.hentai-foundry.com/pictures/user/TonyRa/1086642/Mercy",
        image_urls: %w[https://pictures.hentai-foundry.com/t/TonyRa/1086642/TonyRa-1086642-Mercy.jpg],
        media_files: [{ file_size: 451_297 }],
        page_url: "https://www.hentai-foundry.com/pictures/user/TonyRa/1086642",
        profile_url: "https://www.hentai-foundry.com/user/TonyRa",
        profile_urls: %w[https://www.hentai-foundry.com/user/TonyRa],
        display_name: nil,
        username: "TonyRa",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["mercy", "https://www.hentai-foundry.com/pictures/tagged/mercy"],
          ["mercy_overwatch", "https://www.hentai-foundry.com/pictures/tagged/mercy_overwatch"],
          ["overwatch", "https://www.hentai-foundry.com/pictures/tagged/overwatch"],
          ["overwatch_mercy", "https://www.hentai-foundry.com/pictures/tagged/overwatch_mercy"],
          ["pinups", "https://www.hentai-foundry.com/pictures/tagged/pinups"],
        ],
        dtext_artist_commentary_title: "Mercy",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Thank you for consider supporting me, more hot content
          "PATREON":[http://patreon.com/tonyra_art]
          "X ( Twitter )":[https://twitter.com/tonyra_art]
        EOS
      )
    end

    context "A hentai-foundry picture" do
      strategy_should_work(
        "https://pictures.hentai-foundry.com/t/TonyRa/1086642/TonyRa-1086642-Mercy.jpg",
        image_urls: %w[https://pictures.hentai-foundry.com/t/TonyRa/1086642/TonyRa-1086642-Mercy.jpg],
        media_files: [{ file_size: 451_297 }],
        page_url: "https://www.hentai-foundry.com/pictures/user/TonyRa/1086642",
        profile_url: "https://www.hentai-foundry.com/user/TonyRa",
        profile_urls: %w[https://www.hentai-foundry.com/user/TonyRa],
        display_name: nil,
        username: "TonyRa",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["mercy", "https://www.hentai-foundry.com/pictures/tagged/mercy"],
          ["mercy_overwatch", "https://www.hentai-foundry.com/pictures/tagged/mercy_overwatch"],
          ["overwatch", "https://www.hentai-foundry.com/pictures/tagged/overwatch"],
          ["overwatch_mercy", "https://www.hentai-foundry.com/pictures/tagged/overwatch_mercy"],
          ["pinups", "https://www.hentai-foundry.com/pictures/tagged/pinups"],
        ],
        dtext_artist_commentary_title: "Mercy",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Thank you for consider supporting me, more hot content
          "PATREON":[http://patreon.com/tonyra_art]
          "X ( Twitter )":[https://twitter.com/tonyra_art]
        EOS
      )
    end

    context "A deleted picture" do
      strategy_should_work(
        "https://www.hentai-foundry.com/pictures/user/faustsketcher/279498",
        image_urls: [],
        page_url: "https://www.hentai-foundry.com/pictures/user/faustsketcher/279498",
        username: "faustsketcher",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        profile_url: "https://www.hentai-foundry.com/user/faustsketcher",
        profile_urls: %w[https://www.hentai-foundry.com/user/faustsketcher],
        display_name: nil,
        deleted: true,
      )
    end

    context "An old image url" do
      strategy_should_work(
        "http://pictures.hentai-foundry.com//a/AnimeFlux/219123.jpg",
        image_urls: ["https://pictures.hentai-foundry.com/a/AnimeFlux/219123/AnimeFlux-219123-Mobile_Suit_Equestria_rainbow_run.jpg"],
        media_files: [{ file_size: 258_295 }],
        page_url: "https://www.hentai-foundry.com/pictures/user/AnimeFlux/219123",
        profile_url: "https://www.hentai-foundry.com/user/AnimeFlux",
        profile_urls: %w[https://www.hentai-foundry.com/user/AnimeFlux],
        display_name: nil,
        username: "AnimeFlux",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["animeflux", "https://www.hentai-foundry.com/pictures/tagged/animeflux"],
          ["crossover", "https://www.hentai-foundry.com/pictures/tagged/crossover"],
          ["dash", "https://www.hentai-foundry.com/pictures/tagged/dash"],
          ["evangelion", "https://www.hentai-foundry.com/pictures/tagged/evangelion"],
          ["little", "https://www.hentai-foundry.com/pictures/tagged/little"],
          ["mecha", "https://www.hentai-foundry.com/pictures/tagged/mecha"],
          ["mlp", "https://www.hentai-foundry.com/pictures/tagged/mlp"],
          ["pony", "https://www.hentai-foundry.com/pictures/tagged/pony"],
          ["rainbow", "https://www.hentai-foundry.com/pictures/tagged/rainbow"],
        ],
        dtext_artist_commentary_title: "Mobile Suit Equestria: \"rainbow run\"",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          It's not hentai, I know. I'm posting it anyway, because ponies.
          This is the first of a series of images I'm working on called Mobile Suit Equestria: Friendship Must Advance.
          Pro tip: Plugsuits are a little difficult, but nowhere near as bad as mechanical stuff. Oh god, what have I gotten myself into.
          Anyway, enjoy some Dash.
        EOS
      )
    end

    context "An image url without the extension" do
      strategy_should_work(
        "http://www.hentai-foundry.com/pictures/user/Ganassa/457176/LOL-Swimsuit---Caitlyn-reworked-nude-ver.",
        image_urls: ["https://pictures.hentai-foundry.com/g/Ganassa/457176/Ganassa-457176-LOL_Swimsuit_-_Caitlyn_reworked_nude_ver..jpg"],
        media_files: [{ file_size: 132_296 }],
        page_url: "https://www.hentai-foundry.com/pictures/user/Ganassa/457176",
        profile_url: "https://www.hentai-foundry.com/user/Ganassa",
        profile_urls: %w[https://www.hentai-foundry.com/user/Ganassa],
        display_name: nil,
        username: "Ganassa",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["caitlyn", "https://www.hentai-foundry.com/pictures/tagged/caitlyn"],
          ["commission", "https://www.hentai-foundry.com/pictures/tagged/commission"],
          ["league_of_legends", "https://www.hentai-foundry.com/pictures/tagged/league_of_legends"],
          ["nude", "https://www.hentai-foundry.com/pictures/tagged/nude"],
          ["pinup", "https://www.hentai-foundry.com/pictures/tagged/pinup"],
        ],
        dtext_artist_commentary_title: "LOL Swimsuit - Caitlyn reworked nude ver.",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Commissioned by LP4Ever here comes a new addition to the League of Legends Swimsuit series! Caitlyn... reworked! Nude version!
          Brace yourself, because more LOL girl will come!
          Enjoy!
          [hr]
          You may support Ganassa by joining Hentai United from "this link":[http://ganassa.hentaiunited.com].
        EOS
      )
    end

    context "A post with deeply nested commentary" do
      strategy_should_work(
        "https://www.hentai-foundry.com/pictures/user/LumiNyu/867562/Mona-patreon-winner",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          [b]If you like this picture don't forget to thumbs up and favorite
          [/b][b]"Also you can support my art on ":[https://picarto.tv/LumiNyu][/b][b]"Patreon":[https://www.patreon.com/LumiNyu] and gain instant access to exclusive "patreon":[https://www.patreon.com/LumiNyu] content and also be able to vote for the future set of girls I should draw.[/b]
        EOS
      )
    end

    context "A post with commentary containing quote marks inside the links" do
      strategy_should_work(
        "https://www.hentai-foundry.com/pictures/user/QueenComplex/1079933/Fucc",
        image_urls: %w[https://pictures.hentai-foundry.com/q/QueenComplex/1079933/QueenComplex-1079933-Fucc.jpg],
        media_files: [{ file_size: 239_826 }],
        page_url: "https://www.hentai-foundry.com/pictures/user/QueenComplex/1079933",
        profile_url: "https://www.hentai-foundry.com/user/QueenComplex",
        profile_urls: %w[https://www.hentai-foundry.com/user/QueenComplex],
        display_name: nil,
        username: "QueenComplex",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Beast_Boy", "https://www.hentai-foundry.com/pictures/tagged/Beast_Boy"],
          ["Foursome", "https://www.hentai-foundry.com/pictures/tagged/Foursome"],
          ["Orgy", "https://www.hentai-foundry.com/pictures/tagged/Orgy"],
          ["QueenComplex", "https://www.hentai-foundry.com/pictures/tagged/QueenComplex"],
          ["Raven", "https://www.hentai-foundry.com/pictures/tagged/Raven"],
          ["Robin", "https://www.hentai-foundry.com/pictures/tagged/Robin"],
          ["Starfire", "https://www.hentai-foundry.com/pictures/tagged/Starfire"],
          ["Teen-Titans", "https://www.hentai-foundry.com/pictures/tagged/Teen-Titans"],
        ],
        dtext_artist_commentary_title: "Fucc",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          It's a 4th piece in a set of 6
          Previous ones being - This is a sequel to my drawings "[b]&quot;Butts&quot;[/b]":[https://www.newgrounds.com/art/view/queencomplex/butts], "[b]&quot;Bubbs&quot;[/b]":[https://www.newgrounds.com/art/view/queencomplex/bubbs] and "[b]&quot;Diccs&quot;[/b]":[https://www.newgrounds.com/art/view/queencomplex/diccs]
          "[b]QUEENCOMPLEX.NET[/b]":[https://queencomplex.net]
          The place to see my newest drawings
          and the place to support my work.
          "[b]@Queen_Complexxx[/b]":[https://twitter.com/Queen_Complexxx] - My Twitter
          "[b]mail@queencomplex.net[/b]":[mailto:<span style=]"&quot;>[b]mail@queencomplex.net[/b]":[mailto:<span style=] - My main Email
        EOS
      )
    end
  end
end
