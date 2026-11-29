require "test_helper"

module Source::Tests::Extractor
  class E621ExtractorTest < ActiveSupport::ExtractorTestCase
    context "A normal post URL" do
      strategy_should_work(
        "https://e621.net/posts/3728701",
        image_urls: %w[https://static1.e621.net/data/6d/1a/6d1a6090ea82c2524212499797e7e53a.png],
        media_files: [{ file_size: 1_563_179 }],
        page_url: "https://e621.net/posts/3728701",
        profile_urls: %w[https://www.pixiv.net/users/1549213 https://www.pixiv.net/stacc/daga2626],
        display_name: "DAGASI",
        username: "daga2626",
        tags: [
          ["acting_like_a_cat", "https://e621.net/posts?tags=acting_like_a_cat"],
          ["ambiguous_feral", "https://e621.net/posts?tags=ambiguous_feral"],
          ["ambiguous_gender", "https://e621.net/posts?tags=ambiguous_gender"],
          ["bath", "https://e621.net/posts?tags=bath"],
          ["blush", "https://e621.net/posts?tags=blush"],
          ["bubble", "https://e621.net/posts?tags=bubble"],
          ["daww", "https://e621.net/posts?tags=daww"],
          ["disembodied_hand", "https://e621.net/posts?tags=disembodied_hand"],
          ["duo", "https://e621.net/posts?tags=duo"],
          ["fangs", "https://e621.net/posts?tags=fangs"],
          ["felid", "https://e621.net/posts?tags=felid"],
          ["feral", "https://e621.net/posts?tags=feral"],
          ["fur", "https://e621.net/posts?tags=fur"],
          ["grass", "https://e621.net/posts?tags=grass"],
          ["heart_symbol", "https://e621.net/posts?tags=heart_symbol"],
          ["open_mouth", "https://e621.net/posts?tags=open_mouth"],
          ["plant", "https://e621.net/posts?tags=plant"],
          ["red_blush", "https://e621.net/posts?tags=red_blush"],
          ["soap", "https://e621.net/posts?tags=soap"],
          ["solo_focus", "https://e621.net/posts?tags=solo_focus"],
          ["suds", "https://e621.net/posts?tags=suds"],
          ["teeth", "https://e621.net/posts?tags=teeth"],
          ["uvula", "https://e621.net/posts?tags=uvula"],
          ["dagasi", "https://e621.net/posts?tags=dagasi"],
          ["nintendo", "https://e621.net/posts?tags=nintendo"],
          ["pokemon", "https://e621.net/posts?tags=pokemon"],
          ["generation_9_pokemon", "https://e621.net/posts?tags=generation_9_pokemon"],
          ["pokemon_(species)", "https://e621.net/posts?tags=pokemon_(species)"],
          ["sprigatito", "https://e621.net/posts?tags=sprigatito"],
          ["2022", "https://e621.net/posts?tags=2022"],
          ["digital_media_(artwork)", "https://e621.net/posts?tags=digital_media_(artwork)"],
          ["hi_res", "https://e621.net/posts?tags=hi_res"],
          ["mammal", "https://e621.net/posts?tags=mammal"],
          ["rating:s", "https://e621.net/posts?tags=rating:s"],
        ],
        dtext_artist_commentary_title: "とても良い子に育ちました",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A sample URL" do
      strategy_should_work(
        "https://static1.e926.net/data/preview/6d/1a/6d1a6090ea82c2524212499797e7e53a.jpg",
        image_urls: %w[https://static1.e621.net/data/6d/1a/6d1a6090ea82c2524212499797e7e53a.png],
        media_files: [{ file_size: 1_563_179 }],
        page_url: "https://e621.net/posts?md5=6d1a6090ea82c2524212499797e7e53a",
      )
    end

    context "A self-uploaded post with external source" do
      strategy_should_work(
        "https://e621.net/posts/5497488",
        image_urls: %w[https://static1.e621.net/data/94/c3/94c307b4e9c680f99e85f7cc5c212b58.png],
        media_files: [{ file_size: 376_646 }],
        page_url: "https://e621.net/posts/5497488",
        profile_urls: %w[https://e621.net/users/103838 https://inkbunny.net/MarsMiner https://twitter.com/MarsMinerNsfw https://twitter.com/xVenusSpringx https://www.facebook.com/marsminervenusspring https://picarto.tv/MarsMiner https://www.twitch.tv/martiancanine https://derpibooru.org/profiles/marsminer https://www.patreon.com/martiancanine https://ko-fi.com/J3J35DMV https://streamlabs.com/MarsMiner https://www.pillowfort.social/MarsMiner https://bsky.app/profile/marsminernsfw.bsky.social https://www.deviantart.com/marsminer https://martian-canine.newgrounds.com https://marsminer-venusspring.tumblr.com https://ouremptyworld.tumblr.com https://www.furaffinity.net/user/marsminer https://beta.furrynetwork.com/otterastronaut https://keefkeefthings.tumblr.com https://x.com/mars_miner https://x.com/i/user/729707557],
        display_name: "MarsMiner",
        username: "mars_miner",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Me assuming many different things that turn out to be wildly false. What an otter clown XD",
      )
    end

    context "A sourceless self-uploaded post" do
      strategy_should_work(
        "https://e621.net/posts/3250507",
        image_urls: %w[https://static1.e621.net/data/21/bc/21bc4c5cb770d6e3d28724b6f2ba3a5e.png],
        media_files: [{ file_size: 765_164 }],
        page_url: "https://e621.net/posts/3250507",
        profile_urls: %w[
          https://e621.net/users/366015
          https://www.furaffinity.net/user/bnbigus
          https://bnbigus.newgrounds.com
          https://bsky.app/profile/bnbigus.bsky.social
          https://www.patreon.com/Bnbigus
          https://subscribestar.adult/bnbigus
          https://discord.com/invite/8kpwCUm
          https://linktr.ee/bnbigus
          https://bnbigus.tumblr.com
          https://x.com/bnbigus
        ],
        display_name: nil,
        username: "bnbigus",
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A sourceless second-party post" do
      strategy_should_work(
        "https://e621.net/posts/5311521",
        image_urls: %w[https://static1.e621.net/data/fb/ce/fbce0d0a27d620f37c614ff992b8bc43.png],
        media_files: [{ file_size: 8_275_236 }],
        page_url: "https://e621.net/posts/5311521",
        profile_urls: %w[],
        display_name: nil,
        username: nil,
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A login-blocked post" do
      strategy_should_work(
        "https://e621.net/posts/3381431",
        image_urls: %w[https://static1.e621.net/data/76/8d/768dd80eef0e8e5159625f9ec705a2d3.png],
        media_files: [{ file_size: 9_084_422 }],
        page_url: "https://e621.net/posts/3381431",
        profile_urls: %w[https://inkbunny.net/FoxInShadow https://inkbunny.net/user.php?user_id=273793],
        display_name: nil,
        username: "FoxInShadow",
        dtext_artist_commentary_title: "Rosine and Fiadh",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          Just girls being girls ;)

          Rosine the blue haired doe that belongs to "BChalk":[https://inkbunny.net/BChalk] paying a visit to Fiadh, who belongs to "TobyBaggins":[https://inkbunny.net/TobyBaggins] and who commissioned this piece back in 2022
        EOS
      )
    end

    context "A post with arttag without artist entry" do
      strategy_should_work(
        "https://e621.net/posts/1857735",
        image_urls: %w[https://static1.e621.net/data/af/2d/af2d4d798faf80f122018a552dde76e6.jpg],
        media_files: [{ file_size: 81_799 }],
        page_url: "https://e621.net/posts/1857735",
        profile_urls: %w[https://x.com/Sonicjeremy https://x.com/i/user/852701820090822656],
        display_name: "JeremySide",
        username: "Sonicjeremy",
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "Spent the last couple days modelin some of the designs from \"@JeremeyChinshue\":[https://x.com/JeremeyChinshue]'s \"#somethingseries\":[https://x.com/hashtag/somethingseries]. It's one of the funniest video game parodies I've seen and I had a lotta fun making these guys.",
      )
    end

    context "A post with a deleted source" do
      strategy_should_work(
        "https://e621.net/posts/6305694",
        image_urls: %w[https://static1.e621.net/data/bf/d5/bfd52ec727810f04fa8c897f9c026f5a.jpg],
        media_files: [{ file_size: 165_929 }],
        page_url: "https://e621.net/posts/6305694",
      )
    end

    context "A deleted or nonexistent post" do
      strategy_should_work(
        "https://e621.net/posts/1",
        deleted: true,
        image_urls: [],
        page_url: "https://e621.net/posts/1",
        profile_urls: [],
        tags: [],
      )
    end

    context "A post with a non-web source" do
      strategy_should_work(
        "https://e621.net/posts/5473882",
        image_urls: %w[https://static1.e621.net/data/b7/ff/b7ff8c1b1024125f993dae40ed7efa85.png],
        media_files: [{ file_size: 21_211 }],
        page_url: "https://e621.net/posts/5473882",
      )
    end
    context "Error responses" do
      should "not raise an error when api_response has no file metadata" do
        extractor = Source::Extractor::E621.new("https://e621.net/posts/3728701")
        extractor.stubs(:request).returns({ "success" => false }.with_indifferent_access)

        assert_equal([], extractor.image_urls)
      end

      should "not raise an error when the artists endpoint returns a hash or HTML" do
        extractor = Source::Extractor::E621.new("https://e621.net/posts/3728701")
        extractor.stubs(:api_response).returns({ uploader_id: 123, tags: ["artist"] }.with_indifferent_access)
        extractor.stubs(:request).returns({ "success" => false })

        assert_equal([], extractor.uploader_linked_artists)

        extractor2 = Source::Extractor::E621.new("https://e621.net/posts/3728701")
        extractor2.stubs(:api_response).returns({ uploader_id: 123, tags: ["artist"] }.with_indifferent_access)
        extractor2.stubs(:request).returns(Nokogiri::HTML5.parse("<html><body>Cloudflare</body></html>"))

        assert_equal([], extractor2.uploader_linked_artists)
      end
    end
  end
end
