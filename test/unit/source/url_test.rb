require "test_helper"

class SourceURLTest < ActiveSupport::TestCase
  context "Source::URL" do
    context "parse" do
      should "work for invalid URLs" do
        assert_nil(Source::URL.parse("https://.auone-net.jp/~hakueki/"))
        assert_nil(Source::URL.parse("https://.example.com"))
        assert_nil(Source::URL.parse("https://"))
        assert_nil(Source::URL.parse("https://./"))
        assert_nil(Source::URL.parse("https://!!!.com"))
        assert_nil(Source::URL.parse("https://[]"))
        assert_nil(Source::URL.parse("https://[]:3000"))
        # assert_nil(Source::URL.parse("https://foo@gmail.com"))
      end

      should "work for valid URLs" do
        assert_not_nil(Source::URL.parse("https://foo.com."))
        assert_not_nil(Source::URL.parse("https://user:pass@foo.com:80"))
        assert_not_nil(Source::URL.parse("https://localhost"))
        assert_not_nil(Source::URL.parse("https://127.0.0.1"))
        assert_not_nil(Source::URL.parse("https://127.0.0.1:3000"))
        assert_not_nil(Source::URL.parse("https://[::1]"))
        assert_not_nil(Source::URL.parse("https://[::1]:3000"))
      end

      should "normalize URLs" do
        assert_equal("https://example.com/foo%20%09%0B%0C%0D%0Abar", Source::URL.parse("https://example.com/foo \t\v\f\r\nbar").to_normalized_s)
        assert_equal("https://example.com", Source::URL.parse("https://EXAMPLE.COM").to_normalized_s)
        assert_equal("https://example.com/foo", Source::URL.parse("example.com/foo").to_normalized_s)
        assert_equal("http://example.com/foo", Source::URL.parse("http://example.com/foo").to_normalized_s)
        assert_equal("https://example.com/foo(%3F)%23%2F%25.png?a=b", Source::URL.parse("https://example.com/foo(%3F)%23%2F%25.png?a=b").to_normalized_s)
        assert_equal("https://example.com/東方(%3F).png", Source::URL.parse("https://example.com/%E6%9D%B1%E6%96%B9(%3F).png").to_normalized_s)
        assert_equal("https://example.com/b/c", Source::URL.parse("https://example.com/a/../b/./c").to_normalized_s)
        assert_equal("https://example.com/b", Source::URL.parse("https://example.com/a/%2E%2E/b").to_normalized_s)
        assert_equal("https://example.com/a/..%2Fb", Source::URL.parse("https://example.com/a/..%2Fb").to_normalized_s)
        assert_equal("https://example.com", Source::URL.parse("https://example.com/..").to_normalized_s)
      end

      should "not parse URLs that are too long" do
        Addressable::URI.expects(:heuristic_parse).never

        assert_nil(Source::URL.parse("https://example.com/#{"a" * 2000}"))
        assert_nil(Danbooru::URL.parse("https://example.com/#{"a" * 2000}"))
        assert_nil(Danbooru::URL.normalize("/#{"a" * 2000}", base_url: "https://example.com"))
        assert_raises(Danbooru::URL::Error) { Danbooru::URL.parse!("https://example.com/#{"a" * 2000}") }
      end

      should "parse URLs containing invalid UTF-8" do
        assert_equal("/20140924_45/dnflgmldus_1411489948549jC2ma_PNG/%BD%C3%C1%EE%C7%C3%B7%B9%BE%EE.png", Source::URL.parse("https://cafeptthumb-phinf.pstatic.net/20140924_45/dnflgmldus_1411489948549jC2ma_PNG/%BD%C3%C1%EE%C7%C3%B7%B9%BE%EE.png?type=w1600")&.path)
      end

      should "leave query params containing invalid UTF-8 percent-encoded" do
        url = Danbooru::URL.parse("https://example.com/search?sjis=%82%A0&euckr=%BD%C3%C1%EE&bad=%FF&utf8=%E6%9D%B1&q=a+b%2Bc&empty=&flag")

        assert_equal({ "sjis" => "%82%A0", "euckr" => "%BD%C3%C1%EE", "bad" => "%FF", "utf8" => "東", "q" => "a b+c", "empty" => "", "flag" => nil }, url.params)
        assert(url.params.values.compact.all?(&:valid_encoding?))
        assert_equal("https://example.com/search?sjis=%82%A0", url.with(params: { sjis: url.params[:sjis] }).to_s)
        assert_equal("https://example.com/search?euckr=%BD%C3%C1%EE&x=1", Danbooru::URL.parse("https://example.com/search?euckr=%BD%C3%C1%EE").with_params(x: 1).to_s)
        assert_equal("https://example.com/search?q=100%25AB%82%A0&x=1", Danbooru::URL.parse("https://example.com/search?q=100%25AB%82%A0").with_params(x: 1).to_s)
        assert_equal("https://example.com/search?q=100%25AB", Danbooru::URL.parse("https://example.com/search?q=1").with_params(q: "100%AB").to_s)
      end

      should "treat backslashes in paths as slashes, but leave %5C encoded" do
        assert_equal("https://example.com/a/b/c", Danbooru::URL.parse('https://example.com/a\b\c').to_normalized_s)
        assert_equal(%w[a b c], Danbooru::URL.parse('https://example.com/a\b\c').path_segments)
        assert_equal("https://example.com/a%5Cb/c", Danbooru::URL.parse("https://example.com/a%5Cb/c").to_normalized_s)
        assert_equal(%w[a%5Cb c], Danbooru::URL.parse("https://example.com/a%5Cb/c").path_segments)
      end

      should "not raise on query params containing invalid UTF-8" do
        assert_equal("%FF", Source::URL.parse("https://www.pixiv.net/member.php?id=%FF").params[:id])
      end
    end

    context "the == operator" do
      should "compare URLs strictly" do
        assert(Source::URL.parse("http://google.com") == Source::URL.parse("http://google.com")) # rubocop:disable Lint/BinaryOperatorWithIdenticalOperands

        assert(Source::URL.parse("http://google.com")   != Danbooru::URL.parse("http://google.com"))
        assert(Danbooru::URL.parse("http://google.com") != Source::URL.parse("http://google.com"))
        assert(Source::URL.parse("http://google.com")   != Addressable::URI.parse("http://google.com"))
        assert(Source::URL.parse("http://google.com")   != URI.parse("http://google.com"))
        assert(Source::URL.parse("http://google.com")   != "http://google.com")

        assert(Source::URL.parse("http://google.com") != Source::URL.parse("https://google.com"))
        assert(Source::URL.parse("http://google.com") != Source::URL.parse("http://GOOGLE.com"))
        assert(Source::URL.parse("http://google.com") != Source::URL.parse("http://google.com/"))
        assert(Source::URL.parse("http://google.com") != Source::URL.parse("http://google.com?"))
        assert(Source::URL.parse("http://google.com") != Source::URL.parse("http://google.com#"))
        assert(Source::URL.parse("http://google.com") != Source::URL.parse("http://user:pass@google.com#"))
      end
    end

    context "the === operator" do
      should "compare URLs loosely" do
        # rubocop:disable Style/CaseEquality
        assert(Source::URL.parse("http://google.com") === Source::URL.parse("http://google.com")) # rubocop:disable Lint/BinaryOperatorWithIdenticalOperands

        assert(Source::URL.parse("http://google.com")   === Danbooru::URL.parse("http://google.com"))
        assert(Danbooru::URL.parse("http://google.com") === Source::URL.parse("http://google.com"))
        assert(Source::URL.parse("http://google.com")   === Addressable::URI.parse("http://google.com"))
        assert(Source::URL.parse("http://google.com")   === URI.parse("http://google.com"))
        assert(Source::URL.parse("http://google.com")   === "http://google.com")

        assert(Source::URL.parse("http://google.com") === Source::URL.parse("http://GOOGLE.com"))
        assert(Source::URL.parse("http://google.com") === Source::URL.parse("http://google.com/"))

        assert_not(Source::URL.parse("http://google.com") === Source::URL.parse("https://google.com"))
        assert_not(Source::URL.parse("http://google.com") === Source::URL.parse("http://google.com?"))
        assert_not(Source::URL.parse("http://google.com") === Source::URL.parse("http://google.com#"))
        assert_not(Source::URL.parse("http://google.com") === Source::URL.parse("http://user:pass@google.com#"))
        # rubocop:enable Style/CaseEquality
      end
    end

    context "the #with method" do
      should "replace the given params or parts of the URL" do
        assert_equal("http://google.com/image.jpg?foo=baz", Source::URL.parse("http://google.com/image.jpg?foo=bar").with_params(foo: "baz").to_s)
        assert_equal("http://google.com/image.jpg?foo=", Source::URL.parse("http://google.com/image.jpg?foo=bar").with_params(foo: "").to_s)
        assert_equal("http://google.com/image.jpg", Source::URL.parse("http://google.com/image.jpg?foo=bar").with_params(foo: nil).to_s)

        assert_equal("https://example.com/image.jpg?foo=bar", Source::URL.parse("http://google.com/image.jpg?foo=bar").with(site: "https://example.com").to_s)
        assert_equal("http://google.com/image.png?foo=bar", Source::URL.parse("http://google.com/image.jpg?foo=bar").with(file_ext: "png").to_s)
        assert_equal("http://google.com/test.jpg?foo=bar", Source::URL.parse("http://google.com/image.jpg?foo=bar").with(filename: "test").to_s)
        assert_equal("http://google.com/test.png?foo=bar", Source::URL.parse("http://google.com/image.jpg?foo=bar").with(basename: "test.png").to_s)
      end

      should "raise an error for an invalid site" do
        assert_raises(Danbooru::URL::Error) { Source::URL.parse("http://google.com/image.jpg").with(site: "not a url") }
      end
    end

    context "the #escape method" do
      should "percent-encode special characters, but not Unicode letters" do
        assert_equal("fate%2Fstay_night", Source::URL.escape("fate/stay_night"))
        assert_equal("大丈夫%3Fおっぱい揉む%3F", Source::URL.escape("大丈夫?おっぱい揉む?"))
        assert_equal("%23ef%20-%20a%20tale%23", Source::URL.escape("#ef - a tale#"))
        assert_equal("a%09b%0Ac%0Dd%00e", Source::URL.escape("a\tb\nc\rd\0e"))
        assert_equal("", Source::URL.escape(nil))
        assert_equal("100%25%20%2541", Source::URL.escape("100% %41"))
        assert_equal("100%25AB%2582%25A0", Source::URL.escape("100%AB%82%A0"))
        assert_equal("a%5Cb", Source::URL.escape('a\b'))
      end
    end

    context "the #unescape method" do
      should "decode percent-encoded characters, but leave invalid UTF-8 encoded" do
        assert_equal("a b/東", Source::URL.unescape("a%20b%2F%E6%9D%B1"))
        assert_equal("%82%A0", Source::URL.unescape("%82%A0"))
        assert_equal("a b%FF", Source::URL.unescape("a%20b%FF"))
        assert_equal("", Source::URL.unescape(nil))
      end
    end

    should "classify URLs given as strings" do
      image = "https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png"
      sample = "https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg"
      page = "https://www.pixiv.net/artworks/46324488"
      profile = "https://www.pixiv.net/users/9948"

      assert_equal("Pixiv", Source::URL.site_name(page))

      assert_equal(true, Source::URL.image_url?(image))
      assert_equal(false, Source::URL.image_url?(page))

      assert_equal(true, Source::URL.image_sample?(sample))
      assert_equal(false, Source::URL.image_sample?(image))

      assert_equal(true, Source::URL.page_url?(page))
      assert_equal(false, Source::URL.page_url?(image))

      assert_equal(true, Source::URL.profile_url?(profile))
      assert_equal(false, Source::URL.profile_url?(page))

      assert_equal(true, Source::URL.secondary_url?("https://www.pixiv.net/stacc/noizave"))
      assert_equal(false, Source::URL.secondary_url?(profile))

      assert_equal(true, Source::URL.bad_link?("https://post-phinf.pstatic.net/MjAyMDAyMTVfMjQy/MDAxNTgxNzE2NTY5Njg0.ozzkHtgYHjePRKofX6NbJ_f4gA_4xha9OuLFELr9iAIg.Dm3x5uVIUY0DMlL2vf2JvT3hIucI8gE2lKnTIXcf3Awg.JPEG/%EB%8F%8C1.jpg?type=w1200"))
      assert_equal(false, Source::URL.bad_link?(image))

      assert_equal(true, Source::URL.bad_source?(profile))
      assert_equal(false, Source::URL.bad_source?(page))
    end

    should "convert image URLs given as strings to page and profile URLs" do
      assert_equal("https://www.pixiv.net/artworks/46324488", Source::URL.page_url("https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png"))
      assert_equal("https://www.pixiv.net/stacc/evazion", Source::URL.profile_url("http://i2.pixiv.net/img18/img/evazion/14901720.png"))
    end

    should "return nil for strings that aren't valid URLs" do
      assert_nil(Source::URL.site_name("not a url"))
      assert_nil(Source::URL.image_url?("not a url"))
      assert_nil(Source::URL.image_sample?("not a url"))
      assert_nil(Source::URL.page_url?("not a url"))
      assert_nil(Source::URL.profile_url?("not a url"))
      assert_nil(Source::URL.secondary_url?("not a url"))
      assert_nil(Source::URL.bad_link?("not a url"))
      assert_nil(Source::URL.bad_source?("not a url"))
      assert_nil(Source::URL.page_url("not a url"))
      assert_nil(Source::URL.profile_url("not a url"))
    end
  end
end
