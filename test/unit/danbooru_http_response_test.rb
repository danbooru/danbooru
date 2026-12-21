require "test_helper"

class DanbooruHttpResponseTest < ActiveSupport::TestCase
  def response(**options)
    Danbooru::Http::Response.new(status: 200, uri: "https://example.com/foo", **options)
  end

  context "Danbooru::Http::Response" do
    context "#status" do
      should "have predicates for the status class" do
        assert_equal([true, false, false, false], response(status: 200).status.then { [it.success?, it.redirect?, it.client_error?, it.server_error?] })
        assert_equal([false, true, false, false], response(status: 302).status.then { [it.success?, it.redirect?, it.client_error?, it.server_error?] })
        assert_equal([false, false, true, false], response(status: 404).status.then { [it.success?, it.redirect?, it.client_error?, it.server_error?] })
        assert_equal([false, false, false, true], response(status: 597).status.then { [it.success?, it.redirect?, it.client_error?, it.server_error?] })
      end

      should "behave like an integer" do
        status = response(status: 404).status

        assert_equal(404, status)
        assert(status == 404)
        assert(status != 200)
        assert(status < 500)
        assert(status.in?(400..499))
        assert_equal("failed with code 404 Not Found", "failed with code #{status}")
        assert_equal("591", response(status: 591).status.to_s)
        assert_equal(404, status.to_i)
        assert_equal(:not_found, case status when 404 then :not_found else :other end)
      end

      should "be available as an integer from #code and #status.code" do
        assert_equal([404, Integer], [response(status: 404).code, response(status: 404).code.class])
        assert_equal([404, Integer], [response(status: 404).status.code, response(status: 404).status.code.class])
      end
    end

    context "#headers" do
      should "be case-insensitive" do
        headers = response(headers: { "Content-Type" => "text/html", "X-Rate-Limit-Remaining" => "10" }).headers

        assert_equal("text/html", headers["content-type"])
        assert_equal("text/html", headers["Content-Type"])
        assert_equal("10", headers["x-rate-limit-remaining"])
        assert_nil(headers["Location"])
      end
    end

    context "#mime_type" do
      should "be taken from the Content-Type header without parameters" do
        assert_equal("text/html", response(headers: { "Content-Type" => "Text/HTML; charset=utf-8" }).mime_type)
        assert_nil(response.mime_type)
      end

      should "be overridable" do
        assert_equal("application/json", response(headers: { "Content-Type" => "text/plain" }, mime_type: "application/json").mime_type)
      end
    end

    context "#body" do
      should "return the full body for a streamed response" do
        assert_equal("abc", response(body: %w[a b c].each).body)
        assert_equal("abc", response(body: %w[a b c].each).to_s)
      end

      should "stream the body in chunks" do
        assert_equal(%w[a b c], response(body: %w[a b c].each).enum_for(:each_chunk).to_a)
        assert_equal(%w[abc], response(body: "abc").enum_for(:each_chunk).to_a)
      end

      should "be mutable" do
        assert_equal(Encoding::UTF_8, response(body: "abc".b.freeze).body.force_encoding("utf-8").encoding)
      end
    end

    context "#parse" do
      should "parse JSON responses" do
        assert_equal({ "a" => 1 }, response(body: '{"a":1}', headers: { "Content-Type" => "application/json" }).parse)
        assert_equal({ "a" => 1 }, response(body: '{"a":1}', headers: { "Content-Type" => "application/ld+json" }).parse)
        assert_equal({}, response(body: "", headers: { "Content-Type" => "application/json" }).parse)
      end

      should "parse HTML responses" do
        html = response(body: "<h1>東方</h1>".b, headers: { "Content-Type" => "text/html; charset=utf-8" }).parse

        assert_instance_of(Nokogiri::HTML5::Document, html)
        assert_equal("東方", html.css("h1").text)
      end

      should "only parse XML responses when the caller asks for xml" do
        assert_raises(Danbooru::Http::ParseError) { response(body: "<a><b>1</b></a>", headers: { "Content-Type" => "application/xml" }).parse }
        assert_raises(Danbooru::Http::ParseError) { response(body: "<a><b>1</b></a>", headers: { "Content-Type" => "text/xml" }).parse }
        assert_equal("1", response(body: "<a><b>1</b></a>", headers: { "Content-Type" => "text/xml" }).parse(:xml)[:a][:b])
      end

      should "return nil for HTML that is nested too deeply or has too many attributes" do
        assert_nil(response(body: "#{"<div>" * 1_000}foo#{"</div>" * 1_000}", headers: { "Content-Type" => "text/html" }).parse)
        assert_nil(response(body: "<p #{(1..401).map { |n| "a#{n}" }.join(" ")}>foo</p>", headers: { "Content-Type" => "text/html" }).parse)
      end

      should "raise an error for malformed or empty XML" do
        assert_raises(Danbooru::Http::ParseError) { response(body: "<a><b>").parse(:xml) }
        assert_raises(Danbooru::Http::ParseError) { response(body: "<html><body>hi</html>").parse(:xml) }
        assert_raises(Danbooru::Http::ParseError) { response(body: "").parse(:xml) }
        assert_raises(Danbooru::Http::ParseError) { response(body: '<a type="date">abc</a>').parse(:xml) }
      end

      should "raise an error for unknown content types" do
        assert_raises(Danbooru::Http::ParseError) { response(body: "abc", headers: { "Content-Type" => "text/plain" }).parse }
      end

      should "not include the URL in the error message" do
        response = Danbooru::Http::Response.new(status: 200, uri: "https://example.com/api?access_token=secret", body: "abc", headers: { "Content-Type" => "text/plain" })

        assert_no_match(/secret/, assert_raises(Danbooru::Http::ParseError) { response.parse }.message)
        assert_no_match(/secret/, assert_raises(Danbooru::Http::ParseError) { response.parse(:xml) }.message)
      end
    end

    context "#cookies" do
      should "parse the Set-Cookie headers" do
        cookies = response(headers: { "Set-Cookie" => ["a=1; Path=/", "b=2; Domain=example.com"] }).cookies

        assert_equal({ "a" => "1", "b" => "2" }, cookies.to_h { [it.name, it.value] })
        assert_equal(%w[example.com example.com], cookies.map(&:domain))
      end

      should "ignore cookies for other domains" do
        assert_equal([], response(headers: { "Set-Cookie" => "a=1; Domain=evil.com" }).cookies)
      end
    end

    context "#uri" do
      should "be the URI of the request" do
        assert_equal("/foo", response.uri.path)
      end
    end
  end
end
