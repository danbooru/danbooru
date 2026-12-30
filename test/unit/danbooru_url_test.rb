require "test_helper"

class DanbooruURLTest < ActiveSupport::TestCase
  def parse(url, **options)
    Danbooru::URL.parse(url, **options)
  end

  context "Danbooru::URL" do
    context ".parse" do
      should "split the URL into its components" do
        url = parse("https://user:pass@www.example.co.uk:8080/a/b/image.tar.gz?x=1#top")

        assert_equal("https", url.scheme)
        assert_equal("user", url.http_user)
        assert_equal("pass", url.password)
        assert_equal("www.example.co.uk", url.host)
        assert_equal("example.co.uk", url.domain)
        assert_equal("www", url.subdomain)
        assert_equal(8080, url.port)
        assert_equal(%w[a b image.tar.gz], url.path_segments)
        assert_equal("image.tar.gz", url.basename)
        assert_equal("image.tar", url.filename)
        assert_equal("gz", url.file_ext)
        assert_equal("x=1", url.query)
        assert_equal("top", url.fragment)
      end

      should "return nil for the file name and extension when the URL doesn't have them" do
        assert_nil(parse("https://example.com").basename)
        assert_nil(parse("https://example.com").filename)
        assert_nil(parse("https://example.com").file_ext)
        assert_equal("foo", parse("https://example.com/foo").basename)
        assert_nil(parse("https://example.com/foo").filename)
        assert_nil(parse("https://example.com/foo").file_ext)
      end

      should "return nil for strings that aren't HTTP or HTTPS URLs" do
        assert_nil(parse(nil))
        assert_nil(parse(""))
        assert_nil(parse("ftp://example.com"))
        assert_nil(parse("javascript:alert(1)"))
        assert_nil(parse("https://"))
        assert_nil(parse("https://foo bar.com"))
        assert_nil(parse("https://example.com:port"))
      end

      should "return nil for URLs longer than 2000 characters" do
        assert_not_nil(parse("https://example.com/#{"a" * 1980}"))
        assert_nil(parse("https://example.com/#{"a" * 1981}"))
      end

      should "only accept the given schemes" do
        assert_equal("ftp", parse("ftp://example.com/foo", schemes: %w[ftp]).scheme)
        assert_nil(parse("https://example.com/foo", schemes: %w[ftp]))
      end

      should "accept IP addresses as hosts" do
        assert_equal("127.0.0.1", parse("http://127.0.0.1:3000/").ip_address.to_s)
        assert_equal("::1", parse("http://[::1]/").ip_address.to_s)
        assert_nil(parse("http://127.0.0.1/").domain)
        assert_nil(parse("http://example.com/").ip_address)
      end

      should "ignore the case of the scheme and host" do
        assert_equal("https://example.com/Foo", parse("HTTPS://EXAMPLE.com/Foo").to_normalized_s)
      end

      should "ignore a trailing dot in the host" do
        url = parse("https://www.pixiv.net./artworks/1")

        assert_equal("www.pixiv.net", url.host)
        assert_equal("pixiv.net", url.domain)
        assert_equal("https://www.pixiv.net/artworks/1", url.to_normalized_s)
      end

      should "treat backslashes as slashes and resolve dot segments like browsers do" do
        assert_equal("/a/b", parse('https://example.com\a\b').path)
        assert_equal("/b/c", parse("https://example.com/a/../b/./c").path)
      end

      should "not treat dots next to an encoded newline as dot segments" do
        assert_equal("https://example.com/foo%0A.jpg", parse("https://example.com/foo%0A.jpg").to_normalized_s)
        assert_equal("https://example.com/a/b/..%0Ac/d", parse("https://example.com/a/b/..%0Ac/d").to_normalized_s)
      end

      should "percent-encode Unicode spaces in the path as UTF-8" do
        assert_equal("/a%E3%80%80b%C2%A0c", parse("https://example.com/a\u3000b\u00A0c").path)
        assert_equal("/a%E3%80%80b%C2%A0c", parse("https://example.com/a%E3%80%80b%C2%A0c").path)
      end

      should "decode percent-encoded paths, except for reserved characters and invalid UTF-8" do
        assert_equal("/東方", parse("https://example.com/%E6%9D%B1%E6%96%B9").path)
        assert_equal("/a%2Fb%3Fc%23d%25e", parse("https://example.com/a%2Fb%3Fc%23d%25e").path)
        assert_equal("/%82%A0", parse("https://example.com/%82%A0").path)
      end
    end

    context ".parse!" do
      should "return URLs that are already parsed" do
        url = parse("https://example.com")
        assert_same(url, Danbooru::URL.parse!(url))
      end

      should "explain why a URL is invalid" do
        assert_equal("URL is too long (maximum is 2000 characters)", assert_raises(Danbooru::URL::Error) { Danbooru::URL.parse!("https://example.com/#{"a" * 2000}") }.message)
        assert_equal("ftp://example.com is not a http:// or https:// URL", assert_raises(Danbooru::URL::Error) { Danbooru::URL.parse!("ftp://example.com") }.message)
        assert_equal("foo_bar.com is not a valid hostname", assert_raises(Danbooru::URL::Error) { Danbooru::URL.parse!("https://foo_bar.com") }.message)
      end
    end

    context ".escape" do
      should "escape characters that are special in URLs, but not Unicode characters" do
        assert_equal("100%25AB%26%2B%5C%0A", Danbooru::URL.escape("100%AB&+\\\n"))
      end
    end

    context ".unescape" do
      should "leave bytes that aren't valid UTF-8 percent-encoded" do
        assert_equal("東 ?", Danbooru::URL.unescape("%E6%9D%B1%20%3F"))
        assert_equal("a b%82", Danbooru::URL.unescape("a%20b%82"))
      end
    end

    context ".normalize" do
      should "convert URLs to canonical form" do
        assert_equal("https://example.com/東方%20project", Danbooru::URL.normalize("//example.com/%E6%9D%B1%E6%96%B9 project"))
        assert_equal("https://example.com", Danbooru::URL.normalize("https://example.com/"))
        assert_nil(Danbooru::URL.normalize("mailto:foo@example.com"))
        assert_nil(Danbooru::URL.normalize("https://example.com/#{"a" * 2000}"))
      end

      should "resolve absolute paths against the base URL" do
        assert_equal("https://example.com/foo", Danbooru::URL.normalize("/foo", base_url: "https://example.com/bar/baz"))
        assert_equal("https://example.org/foo", Danbooru::URL.normalize("https://example.org/foo", base_url: "https://example.com"))
        assert_equal("https://example.org/foo", Danbooru::URL.normalize("//example.org/foo", base_url: "https://example.com"))
      end
    end

    context "#params" do
      should "unescape the names and values" do
        assert_equal({ "a" => "1", "b c" => "x y", "東" => "a=b", "empty" => "", "none" => nil }, parse("https://example.com?a=1&b+c=x%20y&%E6%9D%B1=a=b&empty=&&none").params)
        assert_equal("1", parse("https://example.com?a=1").params[:a])
        assert_equal({}, parse("https://example.com").params)
      end
    end

    context "#with" do
      setup do
        @url = parse("https://www.example.com/a/b.jpg?x=1#top")
      end

      should "replace the given components" do
        assert_equal("http://www.example.com/a/b.jpg?x=1#top", @url.with(scheme: "http").to_s)
        assert_equal("http://example.org:81/a/b.jpg?x=1#top", @url.with(site: "http://example.org:81").to_s)
        assert_equal("https://www.example.com/a/c.png?x=1#top", @url.with(basename: "c.png").to_s)
        assert_equal("https://www.example.com/a/c.jpg?x=1#top", @url.with(filename: "c").to_s)
        assert_equal("https://www.example.com/a/b.png?x=1#top", @url.with(file_ext: "png").to_s)
        assert_equal("https://www.example.com/a/b.jpg?y=2%20%263#top", @url.with(params: { y: "2 &3" }).to_s)
        assert_equal("https://www.example.com/a/b.jpg?z=1#top", @url.with("query" => "z=1").to_s)
      end

      should "keep double-escaped characters in the other components" do
        url = parse("https://example.com/a%2525b%2Fc?x=%2525#%2525")

        assert_equal("https://foo.com/a%2525b%2Fc?x=%2525#%2525", url.with(host: "foo.com").to_normalized_s)
      end

      should "return the same URL if nothing changes" do
        assert_same(@url, @url.with(scheme: "https", file_ext: "jpg", params: { x: "1" }))
      end

      should "not change the original URL" do
        @url.with(path: "/foo")
        assert_equal("/a/b.jpg", @url.path)
      end
    end

    context "#with_params and #without_params" do
      should "add, replace, and remove params" do
        url = parse("https://example.com/?a=1&b=2")

        assert_equal({ "a" => "1", "b" => "3", "c" => "4" }, url.with_params(b: "3", c: "4").params)
        assert_equal("https://example.com?b=2", url.without_params(:a).to_s)
        assert_equal("https://example.com", url.without_params(:a, "b").to_s)
      end

      should "not change the meaning of the other params" do
        url = parse("https://example.com/?q=a+%E6%9D%B1%25AB&sjis=%82%A0&a%3Db=c%26d&x=1").without_params(:x)

        assert_equal("q=a%20東%25AB&sjis=%82%A0&a%3Db=c%26d", url.query)
      end
    end

    context "#without" do
      should "remove the given components" do
        url = parse("https://user:pass@example.com:81/a/b.jpg?x=1#top")

        assert_equal("https://user:pass@example.com:81/a/b.jpg", url.without(:query, :fragment).to_s)
        assert_equal("https://user:pass@example.com:81/a?x=1#top", url.without(:basename).to_s)
        assert_equal("https://user:pass@example.com:81/a/b?x=1#top", url.without(:file_ext).to_s)
        assert_equal("https://user:pass@example.com/a/b.jpg?x=1#top", url.without(:port).to_s)
      end
    end

    context "equality" do
      should "compare the original URLs with ==" do
        assert_equal(parse("https://google.com"), parse("https://google.com"))
        assert_not_equal(parse("https://google.com"), parse("https://google.com/"))
        assert_not_equal(parse("https://google.com"), "https://google.com")
        assert_equal(1, [parse("https://google.com"), parse("https://google.com")].uniq.size)
      end

      should "compare the normalized URLs with ===" do
        url = parse("https://www.google.com")

        assert_operator(url, :===, parse("https://WWW.google.com/"))
        assert_operator(url, :===, "https://WWW.google.com/")
        assert_operator(url, :===, /google\.com\z/)
        assert_not_operator(url, :===, "https://www.google.com/foo")
        assert_not_operator(url, :===, /example/)
        assert_not_operator(url, :===, nil)
        assert_not_operator(url, :===, 42)
      end
    end
  end
end
