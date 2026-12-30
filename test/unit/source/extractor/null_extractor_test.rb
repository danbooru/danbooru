require "test_helper"

module Source::Tests::Extractor
  class NullExtractorTest < ActiveSupport::ExtractorTestCase
    context "An image from an unknown site" do
      strategy_should_work(
        "https://www.marv.jp/uploads/title/10787/6722f3b818ad4.jpg",
        image_urls: %w[https://www.marv.jp/uploads/title/10787/6722f3b818ad4.jpg],
        media_files: [{ file_size: 410_739 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A IP-based source" do
      strategy_should_work(
        "https://1.1.1.1/media/social-share.png",
        image_urls: %w[https://1.1.1.1/media/social-share.png],
        media_files: [{ file_size: 192_365 }],
        page_url: nil,
        profile_url: nil,
        profile_urls: %w[],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A profile URL from a site that doesn't have an extractor" do
      strategy_should_work(
        "https://ameblo.jp/hanauta-os",
        image_urls: %w[https://ameblo.jp/hanauta-os],
        page_url: nil,
        profile_url: "https://ameblo.jp/hanauta-os",
        profile_urls: %w[https://ameblo.jp/hanauta-os],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A null source with a referer" do
      strategy_should_work(
        "https://httpbin.org/image/jpeg",
        referer: "https://discord.com/channels/1234567890/1234567890/1234567890",
        image_urls: %w[https://httpbin.org/image/jpeg],
        media_files: [{ file_size: 35_588 }],
        page_url: "https://discord.com/channels/1234567890/1234567890/1234567890",
        profile_url: nil,
        profile_urls: %w[],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "An image with a referer that isn't an HTML page" do
      should "ignore the referer" do
        response = Danbooru::Http::Response.new(status: 200, headers: { "Content-Type" => "application/json" }, body: "{}", uri: "https://example.com/")
        Danbooru::Http.any_instance.stubs(:request).returns(response)

        # These look like a Carrd image and a Misskey image on a custom domain.
        carrd = Source::Extractor.find("https://example.com/assets/images/image02.jpg", "https://example.com/#aboutme", fetch_unknown_sites: true)
        misskey = Source::Extractor.find("https://example.com/files/webpublic-dcab49b3-4ad3-4455-aea0-28aa81ecca48", "https://example.com/notes/995ig09wop", fetch_unknown_sites: true)

        assert_equal(["https://example.com/assets/images/image02.jpg"], carrd.image_urls)
        assert_equal(["https://example.com/files/webpublic-dcab49b3-4ad3-4455-aea0-28aa81ecca48"], misskey.image_urls)
      end
    end

    context "A custom domain when unknown sites aren't allowed" do
      strategy_should_work(
        "https://artgerm.com/dc-comics-b",
        options: { fetch_unknown_sites: false },
        image_urls: %w[https://artgerm.com/dc-comics-b],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A link to a custom domain when unknown sites aren't allowed" do
      strategy_should_work(
        "https://href.li/?https://panchokworkshop.com/520",
        options: { fetch_unknown_sites: false },
        image_urls: %w[https://panchokworkshop.com/520],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end

    context "A link to a custom domain when unknown sites are allowed" do
      strategy_should_work(
        "https://href.li/?https://panchokworkshop.com/520",
        options: { fetch_unknown_sites: true },
        image_urls: [%r{https://blog.kakaocdn.net/dna/S2xgM/btsdPLPqB9a/AAAAAAAAAAAAAAAAAAAAABUg4uPZoC9IVFUvx0lVyPj5nsbqpC1pbGaNA3PAXzKV/img.jpg\?credential=.*&expires=.*&allow_ip=&allow_referer=&signature=.*}],
        media_files: [{ file_size: 160_368 }],
        page_url: "https://panchokworkshop.com/520",
        profile_url: "https://panchokworkshop.com",
        profile_urls: %w[https://panchokworkshop.com],
        display_name: "거친펜촉",
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [
          ["panchokworkshop", "https://panchokworkshop.com/tag/panchokworkshop"],
          ["거친펜촉", "https://panchokworkshop.com/tag/거친펜촉"],
          ["그림방송", "https://panchokworkshop.com/tag/그림방송"],
          ["일러스트", "https://panchokworkshop.com/tag/일러스트"],
          ["포토샵", "https://panchokworkshop.com/tag/포토샵"],
        ],
        dtext_artist_commentary_title: "202110 Mask",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "[image]":[https://blog.kakaocdn.net/dna/S2xgM/btsdPLPqB9a/AAAAAAAAAAAAAAAAAAAAABUg4uPZoC9IVFUvx0lVyPj5nsbqpC1pbGaNA3PAXzKV/img.jpg]

          2023
        EOS
      )
    end

    context "A known site that redirects to a custom domain" do
      # The redirect tests in the sources and artists controller tests depend on this redirect too.
      should "still redirect" do
        assert_equal("https://artgerm.com/dc-comics-b", Danbooru::Http.external.redirect_url("https://artgerm.myportfolio.com/dc-comics-b", method: "GET").to_s)
      end
    end

    context "A known site that redirects to a custom domain when unknown sites aren't allowed" do
      strategy_should_work(
        "https://artgerm.myportfolio.com/dc-comics-b",
        options: { fetch_unknown_sites: false },
        image_urls: [],
        page_url: "https://artgerm.myportfolio.com/dc-comics-b",
        profile_url: "https://artgerm.myportfolio.com",
        profile_urls: %w[https://artgerm.myportfolio.com],
        display_name: nil,
        username: "artgerm",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A known site that redirects to a custom domain when unknown sites are allowed" do
      strategy_should_work(
        "https://artgerm.myportfolio.com/dc-comics-b",
        options: { fetch_unknown_sites: true },
        image_urls: %w[
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/2eed3dd0-3ebb-4159-a8e5-f5ce67f1a579_rw_1200.jpg?h=77e1683694d802138968384e1e2d9648
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/8a3c9941-85f8-48fa-9fb2-d06ced997197_rw_1200.jpg?h=15515d07be405b0774f2a06e06a9b6bd
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/a63961eb-663f-4be6-a3dd-f224d933f76c_rw_1200.jpg?h=26d866c72f450bf76d1681ea62da264b
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/baa6ed83-5fa2-4ddd-911e-0c910ee4b594_rw_1200.jpg?h=195d32b3ba3a2b92da5c135754b9e9dd
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/0ab3a574-c77c-48ec-8229-fca5c200c846_rw_1200.jpg?h=bcc29f95f8b85b9b347d1ede1eb0d25a
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/fdb14b44-7110-4df3-b26c-e0ec4149ec40_rw_1200.jpg?h=95cd0d36d6ad06e5999e697ce2bdc1cb
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/ff7e8422-5756-47e3-944e-dbb8cef0da09_rw_1200.jpg?h=42af643817d2a43d15c0b4c416fc858f
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/6d82039e-8f39-4c93-b359-d5bbacc3bdcc_rw_1200.jpg?h=d3a198cc03bd5d6237ee63f85edb5292
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/3ae88ce9-3987-44c5-b54c-a1d18d1a9b50_rw_1200.jpg?h=c5e71de3d11e129ceb1c1e0618b7810d
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/e2e857d1-4307-46ea-8176-1674cf6bef0b_rw_1200.jpg?h=74f0281e3557d265dbc9ea461c61970b
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/c0ba149c-ad4b-4c43-bf66-93e0e228fca6_rw_600.jpg?h=03864d87ffeb527ab05e770976c8c87e
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/d7d87d2e-3a12-49b3-8dff-f1c828da438e_rw_600.jpg?h=c2c9cdab5f5ec16bba1bbf4fe5f0c46c
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/08dc724e-c31e-4523-8af3-196d46ae5d4a_rw_600.jpg?h=1a6de8f3e9de815570b31cf620f167da
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/25391448-2ad4-43d8-8c14-0bb2d2ab95b4_rw_600.jpg?h=62520541ed337650f8adf3811943f217
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/3df153c1-5b6a-4616-9dae-94e770b54bb4_rw_600.jpg?h=c5735bf22b1fe341bf5649f67d3c1d23
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/6d3be5f8-5fa2-4e81-808a-0d50078824d6_rw_600.jpg?h=f0a381a955131a2d94b50a67ffad3438
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/26b9e086-1cdd-40f4-b1f6-1b037e1ed40d_rw_600.jpg?h=cd59f1d2f8ee979dcc290a9345ae19ba
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/046bde95-926b-4879-85ec-530c50bc8a21_rw_1200.jpg?h=3e448f8f610c3603ed708646ff997487
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/fc4612e8-2b06-4e4d-9fc1-d2426f403256_rw_600.jpg?h=2a724854a5c05ef03704e812c548583b
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/8510b012-d6bb-439a-9c77-bc90860a5f9f_rw_1200.jpg?h=fa80f42f182535a6adee1f077d6478ed
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/8aaa6e0a-3529-4a28-b86f-ccd4c8e6c4da_rw_1200.jpg?h=53df14373330c5dcd4c6d009cfe79302
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/8d57769c-1281-4e1d-88f6-9a3dac2fe908_rw_1200.jpg?h=1a99412b28422bba44e4c2e7e236aa8b
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/f61653fd-14b7-42a2-a907-07d0b8cc6d7f_rw_1200.jpg?h=2a6f891e62a1b8a69e9993fb1aa10436
          https://cdn.myportfolio.com/3a87c4599bde55ea6e62b2756c9e48ab/fd789c3a-c59b-40ed-bbd8-a9df7cf6cb9f_rw_600.jpg?h=c9aa168f922f8f6f9b1810203c12ffcc
        ],
        media_files: [
          { file_size: 375_771 },
          { file_size: 376_614 },
          { file_size: 269_579 },
          { file_size: 405_080 },
          { file_size: 234_007 },
          { file_size: 327_279 },
          { file_size: 377_935 },
          { file_size: 382_858 },
          { file_size: 383_752 },
          { file_size: 398_324 },
          { file_size: 169_155 },
          { file_size: 308_489 },
          { file_size: 188_284 },
          { file_size: 293_803 },
          { file_size: 296_693 },
          { file_size: 215_767 },
          { file_size: 219_426 },
          { file_size: 309_855 },
          { file_size: 185_610 },
          { file_size: 241_673 },
          { file_size: 261_060 },
          { file_size: 309_888 },
          { file_size: 251_733 },
          { file_size: 211_057 },
        ],
        page_url: "https://artgerm.myportfolio.com/dc-comics-b",
        profile_url: "https://artgerm.myportfolio.com",
        profile_urls: %w[https://artgerm.myportfolio.com],
        display_name: "Stanley Artgerm Lau",
        username: "artgerm",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "DC Comics 3",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A known site that redirects to another known site when unknown sites aren't allowed" do
      strategy_should_work(
        "https://at.tumblr.com/everythingfox/everythingfox-so-sleepy/d842mqsx8lwd",
        options: { fetch_unknown_sites: false },
        page_url: "https://everythingfox.tumblr.com/post/701872943963226112",
        profile_url: "https://everythingfox.tumblr.com",
        profile_urls: %w[https://everythingfox.tumblr.com https://www.tumblr.com/blog/view/t:TQ_U5i4OlLu9TxRYtxAdzg],
        username: "everythingfox",
      )
    end

    context "An extractor when unknown sites aren't allowed" do
      should "not treat sites that only look like a known site as known" do
        extractor = Source::Extractor.find("https://artgerm.com/dc-comics-b")

        assert_equal(true, extractor.can_fetch?("https://artgerm.myportfolio.com/dc-comics-b"))
        assert_equal(true, extractor.can_fetch?("https://www.pixiv.net/artworks/46324488"))

        assert_equal(false, extractor.can_fetch?("https://artgerm.com/dc-comics-b"))
        assert_equal(false, extractor.can_fetch?("https://blogspot.org"))
        assert_equal(false, extractor.can_fetch?("https://pinterest.io"))
        assert_equal(false, extractor.can_fetch?("https://d36cz9buwru1tt.cloudfront.net/"))
        assert_equal(false, extractor.can_fetch?("http://nekomataya.net/diarypro/data/upfile/66-1.jpg"))
        assert_equal(false, extractor.can_fetch?("https://1.1.1.1/"))
      end
    end

    context "A nested extractor" do
      should "use the original extractor's setting for unknown sites" do
        [true, false].each do |allowed|
          original = Source::Extractor.find("https://artgerm.com/dc-comics-b", fetch_unknown_sites: allowed)
          nested = Source::Extractor.find("https://artgerm.myportfolio.com/dc-comics-b", parent_extractor: original)
          nested_twice = Source::Extractor.find("https://panchokworkshop.com/520", parent_extractor: nested)

          assert_equal(allowed, nested.fetch_unknown_sites?)
          assert_equal(allowed, nested_twice.fetch_unknown_sites?)
        end
      end
    end

    context "An extractor that gets a response it can't parse" do
      should "return nil from parsed_get" do
        response = Danbooru::Http::Response.new(status: 200, headers: { "Content-Type" => "text/xml" }, body: "<foo/>", uri: "https://example.com/")
        Danbooru::Http.any_instance.stubs(:request).returns(response)

        assert_nil(Source::Extractor.find("https://example.com/").parsed_get("https://example.com/"))
      end

      should "return nil from parsed_get for malformed XML" do
        response = Danbooru::Http::Response.new(status: 200, headers: { "Content-Type" => "text/html" }, body: "<html><body>error</html>", uri: "https://example.com/")
        Danbooru::Http.any_instance.stubs(:request).returns(response)

        assert_nil(Source::Extractor.find("https://example.com/").parsed_get("https://example.com/", format: :xml))
      end
    end

    context "A file:// source" do
      strategy_should_work(
        "file://image.jpg",
        image_urls: [],
        page_url: nil,
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        tags: [],
        tag_name: nil,
        artist_name: nil,
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: nil,
        artist_commentary_desc: nil,
        dtext_artist_commentary_title: nil,
        dtext_artist_commentary_desc: nil,
      )
    end
  end
end
