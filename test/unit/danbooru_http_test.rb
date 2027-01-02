require "test_helper"
require "webrick/https"

class DanbooruHttpTest < ActiveSupport::TestCase
  self.use_vcr = false

  def httpbin_url(path = "")
    "https://httpbingo.org/#{path}"
  end

  # Start a local server that answers the Nth request with the Nth response, or the last one once they run out, and
  # yield its URL and the requests it has received. Each response is `[status, headers, body]`, `:close` to close the
  # connection without answering, or a proc that returns one of those. It's a plain TCP server because WEBrick changes
  # some responses, like adding a Location header to every 3xx response.
  def with_scripted_server(*responses)
    server = TCPServer.new("127.0.0.1", 0)
    requests = []
    thread = Thread.new do
      loop do
        Thread.new(server.accept) do |client|
          request = +""
          request << client.readpartial(65_536) until request.include?("\r\n\r\n")
          body_length = request[/^content-length: *(\d+)/i, 1].to_i
          received = request.bytesize - request.index("\r\n\r\n") - 4
          request << client.read(body_length - received) if received < body_length
          requests << request

          response = responses[[requests.size, responses.size].min - 1]
          response = response.call if response.respond_to?(:call)
          next if response == :close

          status, headers, body = response
          client.write("HTTP/1.1 #{status} Status\r\n")
          headers.to_h.merge("Content-Length" => body.to_s.bytesize, "Connection" => "close").each { |name, value| client.write("#{name}: #{value}\r\n") }
          client.write("\r\n#{body}")
        rescue IOError, SystemCallError
          nil
        ensure
          client.close
        end
      end
    end

    yield "http://127.0.0.1:#{server.addr[1]}/", requests
  ensure
    thread&.kill
    server&.close
  end

  # Start a local server that returns the given body for every request, and yield its URL. With `ssl: true`, the server
  # uses HTTPS with a self-signed certificate.
  def with_local_server(body, gzip: false, content_type: "text/html", ssl: false)
    server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: 0, Logger: WEBrick::Log.new(File::NULL), AccessLog: [], SSLEnable: ssl, SSLCertName: [["CN", "127.0.0.1"]])
    server.mount_proc("/") do |_request, response|
      response.content_type = content_type
      response["Content-Encoding"] = "gzip" if gzip
      response.body = gzip ? ActiveSupport::Gzip.compress(body) : body
    end
    thread = Thread.new { server.start }

    yield "#{ssl ? "https" : "http"}://127.0.0.1:#{server.config[:Port]}/"
  ensure
    server&.shutdown
    thread&.join
  end

  # Start a local server where `/redirect?to=<url>&status=<code>` redirects to the given URL, `/headers` returns the
  # request headers as JSON, and `/echo` returns the request method, headers, and body as JSON. The server is reachable
  # as both 127.0.0.1 and localhost, which are different origins.
  def with_redirect_server
    server = WEBrick::HTTPServer.new(BindAddress: "127.0.0.1", Port: 0, Logger: WEBrick::Log.new(File::NULL), AccessLog: [])
    server.mount_proc("/redirect") do |request, response|
      query = WEBrick::HTTPUtils.parse_query(request.query_string.to_s)
      response.status = (query["status"] || 302).to_i
      response["Location"] = query["to"]
    end
    server.mount_proc("/headers") do |request, response|
      response.content_type = "application/json"
      response.body = request.header.transform_values(&:first).to_json
    end
    server.mount_proc("/echo") do |request, response|
      response.content_type = "application/json"
      response.body = {
        method: request.request_method,
        headers: request.header.transform_values(&:first),
        body: request.body.to_s,
      }.to_json
    end
    thread = Thread.new { server.start }

    yield server.config[:Port]
  ensure
    server&.shutdown
    thread&.join
  end

  context "Danbooru::Http" do
    context "#get method" do
      should "work for all basic methods" do
        %i[get head put post delete].each do |method|
          response = Danbooru::Http.send(method, httpbin_url("status/200"))
          assert_equal(200, response.status)
        end
      end

      should "follow redirects" do
        response = Danbooru::Http.get(httpbin_url("absolute-redirect/3"))
        assert_equal(200, response.status)
      end

      should "fail if redirected too many times" do
        response = Danbooru::Http.get(httpbin_url("absolute-redirect/10"))
        assert_equal(596, response.status)
        assert_equal("", response.body)
      end

      should "fail if the request takes too long to connect" do
        response = Danbooru::Http.timeout(1).get(httpbin_url("delay/5"))
        assert_equal(597, response.status)
        assert_equal("", response.body)
      end

      should "fail if the request takes too long to download" do
        response = Danbooru::Http.timeout(1).get(httpbin_url("drip?duration=5&numbytes=10"))
        assert_equal(597, response.status)
        assert_equal("", response.body)
      end

      should "return a 5xx error if the domain can't be resolved" do
        response = Danbooru::Http.get("http://doesnotexist.donmai.us")
        assert_equal(598, response.status)
        assert_equal("", response.body)
      end

      should "return a 5xx error if the SSL certificate is invalid" do
        with_local_server("<p>hello</p>", ssl: true) do |url|
          response = Danbooru::Http.get(url)

          assert_equal(590, response.status)
          assert_equal("", response.body.to_s)
        end
      end

      should "parse JSON responses with a charset that Ruby can't decode" do
        %w[utf-7 utf-16].each do |charset|
          with_local_server({ name: "touhou" }.to_json, content_type: "application/json; charset=#{charset}") do |url|
            assert_equal({ "name" => "touhou" }, Danbooru::Http.parsed_get(url))
          end
        end
      end

      should "parse JSON responses that aren't in UTF-8" do
        body = { a: "東方" }.to_json.encode("Shift_JIS")

        with_scripted_server([200, { "Content-Type" => "application/json; charset=Shift_JIS" }, body]) do |url|
          assert_equal({ "a" => "東方" }, Danbooru::Http.parsed_get(url))
        end
      end

      should "decompress gzipped responses under the max size" do
        with_local_server("<p>hello</p>", gzip: true) do |url|
          response = Danbooru::Http.max_size(1_000).get(url)

          assert_equal(200, response.status)
          assert_equal("<p>hello</p>", response.to_s)
        end
      end

      should "decompress highly compressed downloads in small chunks" do
        with_local_server("a" * 50_000_000, gzip: true, content_type: "image/png") do |url|
          response = Danbooru::Http.max_size(100_000_000).send(:request, :get, url, buffer: false)
          sizes = response.enum_for(:each_chunk).map(&:bytesize)

          assert_equal(50_000_000, sizes.sum)
          assert_operator(sizes.max, :<=, Danbooru::Http::MaxSize::Stream::INFLATE_SIZE * 1100) # gzip expands data at most about 1032x
        end
      end

      should "fail if a gzipped response is too large after decompression" do
        with_local_server("a" * 10_000, gzip: true) do |url|
          response = Danbooru::Http.max_size(1_000).get(url)

          assert_equal(595, response.status)
          assert_equal("", response.body)
        end
      end

      should "fail if an uncompressed response is too large" do
        with_local_server("a" * 10_000) do |url|
          response = Danbooru::Http.max_size(1_000).get(url)

          assert_equal(595, response.status)
          assert_equal("", response.body)
        end
      end

      should "not fail for HEAD requests to large files" do
        with_local_server("a" * 10_000) do |url|
          response = Danbooru::Http.max_size(1_000).head(url)

          assert_equal(200, response.status)
        end
      end

      should "return nil from parsed_get if the response is too large" do
        with_local_server("<p>#{"a" * 10_000}</p>", gzip: true) do |url|
          assert_nil(Danbooru::Http.max_size(1_000).parsed_get(url))
        end
      end

      should "return nil from parsed_get if the html is nested too deeply" do
        with_local_server("#{"<div>" * 1_000}foo#{"</div>" * 1_000}") do |url|
          assert_nil(Danbooru::Http.parsed_get(url))
        end
      end

      should "return an empty hash from parsed_get if a JSON response contains invalid UTF-8" do
        with_local_server("{\"name\": \"\xFF\"}", content_type: "application/json") do |url|
          assert_equal({}, Danbooru::Http.parsed_get(url))
        end
      end

      should "return nil when parsing html with too many attributes on one element" do
        with_local_server("<p #{(1..401).map { |n| "a#{n}" }.join(" ")}>foo</p>") do |url|
          assert_nil(Danbooru::Http.get(url).parse)
        end
      end

      should "automatically parse html responses" do
        response = Danbooru::Http.get(httpbin_url("html"))
        assert_equal(200, response.status)
        assert_instance_of(Nokogiri::HTML5::Document, response.parse)
        assert_equal("Herman Melville - Moby-Dick", response.parse.css("h1").text)
      end

      should "only parse xml responses when the caller asks for xml" do
        with_local_server("<user><name>foo</name></user>", content_type: "text/xml") do |url|
          response = Danbooru::Http.get(url)

          assert_raises(Danbooru::Http::ParseError) { response.parse }
          assert_equal("foo", response.parse(:xml).dig(:user, :name))
        end

        with_local_server("<user><name>foo</name></user>", content_type: "application/xml") do |url|
          response = Danbooru::Http.get(url)

          assert_raises(Danbooru::Http::ParseError) { response.parse }
          assert_equal("foo", response.parse(:xml).dig(:user, :name))
        end
      end

      should "return nil from parsed_get if the response can't be parsed" do
        with_local_server("<user><name>foo</name></user>", content_type: "text/xml") do |url|
          assert_nil(Danbooru::Http.parsed_get(url))
        end
      end

      should "track cookies between requests" do
        http = Danbooru::Http.use(:session)

        resp1 = http.get(httpbin_url("cookies/set?abc=1"))
        resp2 = http.get(httpbin_url("cookies/set?def=2"))
        resp3 = http.get(httpbin_url("cookies"))
        assert_equal({ abc: "1", def: "2" }, resp3.parse["cookies"].symbolize_keys)

        resp4 = http.cookies(def: 3, ghi: 4).get(httpbin_url("cookies"))
        assert_equal({ abc: "1", def: "3", ghi: "4" }, resp4.parse["cookies"].symbolize_keys)
      end

      should "stop sending a cookie after the site deletes it" do
        http = Danbooru::Http.new

        http.get("https://httpbingo.org/cookies/set?abc=1&def=2")
        assert_equal({ "abc" => "1", "def" => "2" }, http.get("https://httpbingo.org/cookies").parse["cookies"])

        http.get("https://httpbingo.org/cookies/delete?abc")
        assert_equal({ "def" => "2" }, http.get("https://httpbingo.org/cookies").parse["cookies"])
      end

      should "work for a URL with an invalid percent-escape in the query string" do
        resp = Danbooru::Http.get(httpbin_url("get?q=100%zz"))

        assert_equal(200, resp.status)
        assert_equal(["100%zz"], resp.parse["args"]["q"])
      end

      should "not change other invalid percent-escapes in the query string" do
        resp = Danbooru::Http.get(httpbin_url("get?q=100%"))
        assert_equal(200, resp.status)
        assert_equal(httpbin_url("get?q=100%"), resp.uri.to_s)

        resp = Danbooru::Http.get(httpbin_url("get?q=%4z"))
        assert_equal(200, resp.status)
        assert_equal(httpbin_url("get?q=%4z"), resp.uri.to_s)

        resp = Danbooru::Http.get(httpbin_url("get?q=%%41"))
        assert_equal(200, resp.status)
        assert_equal(httpbin_url("get?q=%%41"), resp.uri.to_s)
      end

      should "work for a URL with Unicode characters in the fragment" do
        resp = Danbooru::Http.get(httpbin_url("get#東方"))
        assert_equal(200, resp.status)
      end

      should "work for a URL with an invalid percent-escape in the fragment" do
        assert_equal(200, Danbooru::Http.get(httpbin_url("get#100%")).status)
        assert_equal(200, Danbooru::Http.get(httpbin_url("get#%4z")).status)
        assert_equal(200, Danbooru::Http.get(httpbin_url("get#%zz")).status)
      end

      should "work for a URL containing special characters" do
        resp = Danbooru::Http.get(httpbin_url("anything/foo 😃`~!@$%^&*()_-+={}[]|\\:;\"'<>,./?bar=baz 😃`~!@$^&*()_-+={}[]|\\:;',./&blah😃#hash"))

        assert_equal(200, resp.status)
        assert_equal(httpbin_url("anything/foo%20%F0%9F%98%83%60~!@$%25%5E&*()_-+=%7B%7D%5B%5D%7C%5C:;%22'%3C%3E,./?bar=baz%20%F0%9F%98%83`~!@$^&*()_-+={}[]|\\:;',./&blah%F0%9F%98%83#hash"), resp.uri.to_s)
        assert_equal(resp.uri.omit(:fragment).to_s, resp.parse["url"])
      end

      should "work for a URL containing percent-encoded characters" do
        resp = Danbooru::Http.get(httpbin_url("anything/foo%20bar%2Fbaz"))

        assert_equal(200, resp.status)
        assert_equal(httpbin_url("anything/foo%20bar%2Fbaz"), resp.uri.to_s)
        assert_equal(httpbin_url("anything/foo%20bar%2Fbaz"), resp.parse["url"])
      end

      should "work for a URL containing Unicode characters" do
        resp = Danbooru::Http.get(httpbin_url("anything/東方"))
        assert_equal(200, resp.status)
        assert_equal(httpbin_url("anything/%E6%9D%B1%E6%96%B9"), resp.parse["url"])
      end

      should "not normalize Unicode characters to NFC form" do
        resp = Danbooru::Http.head(httpbin_url("anything/\u30D5\u3099")) # U+30D5 U+3099 = ブ ('KATAKANA LETTER HU', 'COMBINING KATAKANA-HIRAGANA VOICED SOUND MARK')
        assert_equal(httpbin_url("anything/%E3%83%95%E3%82%99"), resp.uri.to_s)

        resp = Danbooru::Http.head(httpbin_url("anything/雨模様［サブスクジャケット］.jpeg"))
        assert_equal("%E9%9B%A8%E6%A8%A1%E6%A7%98%EF%BC%BB%E3%82%B5%E3%83%95%E3%82%99%E3%82%B9%E3%82%AF%E3%82%B7%E3%82%99%E3%83%A3%E3%82%B1%E3%83%83%E3%83%88%EF%BC%BD.jpeg", resp.uri.path.split("/").last)
      end

      should "work for a Source::URL" do
        resp = Danbooru::Http.get(Source::URL.parse("https://www.google.com"))

        assert_equal(200, resp.status)
      end

      should "work for a Source::URL that returns an error" do
        resp = Danbooru::Http.get(Source::URL.parse("https://www.google.dne"))

        assert_equal(598, resp.status)
      end

      should "return a 599 error if a gzipped response can't be decompressed" do
        with_scripted_server([200, { "Content-Encoding" => "gzip" }, "not gzip"]) do |url|
          assert_equal(599, Danbooru::Http.get(url).status)
        end
      end

      should "include the response in the error for a failed get! request" do
        error = assert_raises(Danbooru::Http::Error) do
          Danbooru::Http.new.get!(httpbin_url("status/404"))
        end

        assert_equal(404, error.response.status)
      end

      should "return the response for a successful get! request" do
        with_scripted_server([200, {}, "abc"]) do |url|
          response = Danbooru::Http.new.get!(url)

          assert_equal(200, response.status)
          assert_equal("abc", response.body)
        end
      end

      should "return a Danbooru::Http::Response" do
        with_local_server("<p>hello</p>") do |url|
          response = Danbooru::Http.get(url)

          assert_instance_of(Danbooru::Http::Response, response)
          assert_equal([200, "text/html", "<p>hello</p>", url], [response.status, response.mime_type, response.body, response.uri.to_s])
          assert_equal("hello", response.parse.css("p").text)
        end
      end

      should "return a Danbooru::Http::Response for failed requests" do
        response = Danbooru::Http.public_only.get("http://127.0.0.1/foo.txt")

        assert_instance_of(Danbooru::Http::Response, response)
        assert_equal([591, "", "http://127.0.0.1/foo.txt"], [response.status, response.body, response.uri.to_s])
      end

      should "override the content type with the format option" do
        with_local_server('{"a":1}', content_type: "text/plain") do |url|
          response = Danbooru::Http.get(url, format: :json)

          assert_equal("application/json", response.mime_type)
          assert_equal({ "a" => 1 }, response.parse)
        end
      end
    end

    context "#post method" do
      should "follow 302 redirects with a GET" do
        response = Danbooru::Http.get(httpbin_url("redirect-to?url=#{httpbin_url("get")}"))
        assert_equal(200, response.status)
      end

      should "work for POST requests with JSON encoded bodies" do
        response = Danbooru::Http.post(httpbin_url("/post"), json: { foo: "bar" })
        assert_equal(200, response.status)
      end
    end

    context "#post! method" do
      should "raise an error if the request fails" do
        with_scripted_server([200, {}, "ok"], [500, {}, "oops"]) do |url|
          assert_equal("ok", Danbooru::Http.new.post!(url).to_s)

          error = assert_raises(Danbooru::Http::Error) { Danbooru::Http.new.post!(url) }
          assert_equal("POST #{url} failed (HTTP 500 Internal Server Error)", error.message)
        end
      end
    end

    context "#auth method" do
      should "send the Authorization header" do
        with_scripted_server([200, {}, ""]) do |url, requests|
          Danbooru::Http.auth("Bearer token").get(url)

          assert_match(/^Authorization: Bearer token\r$/, requests.sole)
        end
      end
    end

    context "#proxy method" do
      should "send requests to the proxy with the proxy's username and password" do
        with_scripted_server([200, {}, "from proxy"]) do |url, requests|
          response = Danbooru::Http.proxy(url: url.sub("http://", "http://user:pass@")).get("http://example.com/foo")

          assert_equal("from proxy", response.to_s)
          assert_match(%r{\AGET http://example.com/foo HTTP/1.1\r$}, requests.sole)
          assert_match(/^Proxy-Authorization: Basic #{Base64.strict_encode64("user:pass")}\r$/, requests.sole)
        end
      end

      should "be used for external requests when the http_proxy setting is set" do
        with_scripted_server([200, {}, "from proxy"]) do |url, requests|
          Danbooru.config.stubs(:http_proxy).returns(url)

          assert_equal("from proxy", Danbooru::Http.external.get("http://example.com/foo").to_s)
          assert_includes(requests.sole, "User-Agent: #{Danbooru::Http::DEFAULT_USER_AGENT}\r\n")
        end
      end

      should "send requests directly when there's no proxy" do
        with_scripted_server([200, {}, "direct"]) do |url|
          assert_equal("direct", Danbooru::Http.proxy(url: nil).get(url).to_s)
        end
      end
    end

    context "logger feature" do
      should "log the headers of requests and responses" do
        with_scripted_server([404, { "X-Foo": "bar" }, "body"]) do |url|
          output = StringIO.new
          response = Danbooru::Http.use(logger: { logger: Logger.new(output) }).headers("X-Api-Version": "2").post(url)

          assert_equal(404, response.status)
          assert_match(/> POST #{Regexp.escape(url)}\n(.+\n)*X-Api-Version: 2\n/, output.string)
          assert_match(/< 404 \| #{Regexp.escape(url)}\n(.+\n)*X-Foo: bar\n/, output.string)
        end
      end
    end

    context "redirector feature" do
      should "return 3xx responses without a Location header as they are" do
        with_scripted_server([300, {}, ""]) do |url|
          assert_equal(300, Danbooru::Http.get(url).status)
        end
      end

      should "remove custom headers when redirecting to a different host" do
        with_redirect_server do |port|
          to = Danbooru::URL.escape("http://localhost:#{port}/headers")
          http = Danbooru::Http.new.headers("X-Api-Key": "secret", "X-Csrf-Token": "token", "User-Agent": "test", "Accept": "application/json")
          headers = http.parsed_get("http://127.0.0.1:#{port}/redirect?to=#{to}")

          assert_equal("localhost:#{port}", headers["host"])
          assert_equal("test", headers["user-agent"])
          assert_equal("application/json", headers["accept"])
          assert_nil(headers["x-api-key"])
          assert_nil(headers["x-csrf-token"])
        end
      end

      should "keep custom headers when redirecting to the same host" do
        with_redirect_server do |port|
          to = Danbooru::URL.escape("http://127.0.0.1:#{port}/headers")
          http = Danbooru::Http.new.headers("X-Api-Key": "secret")
          headers = http.parsed_get("http://127.0.0.1:#{port}/redirect?to=#{to}")

          assert_equal("secret", headers["x-api-key"])
        end
      end

      should "not restore stripped headers when a cross-origin redirect bounces back to the original host" do
        with_redirect_server do |port|
          final = Danbooru::URL.escape("http://127.0.0.1:#{port}/headers")
          bounce = Danbooru::URL.escape("http://localhost:#{port}/redirect?to=#{final}")
          http = Danbooru::Http.new.headers("X-Api-Key": "secret", "Authorization": "Bearer token")
          headers = http.parsed_get("http://127.0.0.1:#{port}/redirect?to=#{bounce}")

          assert_equal("127.0.0.1:#{port}", headers["host"])
          assert_nil(headers["x-api-key"])
          assert_nil(headers["authorization"])
        end
      end

      should "only follow redirects that are allowed" do
        with_redirect_server do |port|
          http = Danbooru::Http.new.follow(allow: ->(from, to) { from.host == to.host })
          allowed = Danbooru::URL.escape("http://127.0.0.1:#{port}/headers")
          prohibited = Danbooru::URL.escape("http://localhost:#{port}/headers")
          bounce = Danbooru::URL.escape("http://127.0.0.1:#{port}/redirect?to=#{prohibited}")

          assert_equal(200, http.get("http://127.0.0.1:#{port}/redirect?to=#{allowed}").status)
          assert_equal(596, http.get("http://127.0.0.1:#{port}/redirect?to=#{prohibited}").status)
          assert_equal(596, http.get("http://127.0.0.1:#{port}/redirect?to=#{bounce}").status)
        end
      end

      should "resolve relative redirects against the previous redirect's host" do
        with_redirect_server do |port|
          bounce = Danbooru::URL.escape("http://localhost:#{port}/redirect?to=/headers")
          http = Danbooru::Http.new.headers("X-Api-Key": "secret")
          headers = http.parsed_get("http://127.0.0.1:#{port}/redirect?to=#{bounce}")

          assert_equal("localhost:#{port}", headers["host"])
          assert_nil(headers["x-api-key"])
        end
      end

      should "follow redirects to URLs with unescaped UTF-8 characters" do
        with_scripted_server([302, { "Location" => "/日本語.jpg" }, ""], [200, {}, "ok"]) do |url, requests|
          assert_equal("ok", Danbooru::Http.get(url).body)
          assert_match(%r{\AGET /%E6%97%A5%E6%9C%AC%E8%AA%9E\.jpg HTTP}, requests.second)
        end
      end

      should "follow redirects to URLs with unescaped characters that aren't UTF-8" do
        with_scripted_server([302, { "Location" => "/caf\xE9" }, ""], [200, {}, "ok"]) do |url, requests|
          assert_equal("ok", Danbooru::Http.get(url).body)
          assert_match(%r{\AGET /caf%E9 HTTP}, requests.second)
        end
      end

      should "convert POST to GET and drop the body on a cross-origin 301 redirect" do
        with_redirect_server do |port|
          to = Danbooru::URL.escape("http://localhost:#{port}/echo")
          http = Danbooru::Http.new.headers("X-Api-Key": "secret")
          response = http.post("http://127.0.0.1:#{port}/redirect?status=301&to=#{to}", json: { key: "secret" })
          data = response.parse

          assert_equal(200, response.status)
          assert_equal("GET", data["method"])
          assert_equal("", data["body"])
          assert_nil(data.dig("headers", "x-api-key"))
          assert_nil(data.dig("headers", "content-type"))
          assert_nil(data.dig("headers", "content-length"))
        end
      end

      should "return a 596 error for redirects to invalid URLs" do
        with_redirect_server do |port|
          to = Danbooru::URL.escape("http://example.com:99999/")
          response = Danbooru::Http.get("http://127.0.0.1:#{port}/redirect?to=#{to}")

          assert_equal(596, response.status)
        end
      end

      should "fail with a 596 error on cross-origin 307 and 308 redirects when the request has a body" do
        with_redirect_server do |port|
          [307, 308].each do |status|
            to = Danbooru::URL.escape("http://localhost:#{port}/echo")
            response = Danbooru::Http.post("http://127.0.0.1:#{port}/redirect?status=#{status}&to=#{to}", json: { key: "secret" })

            assert_equal(596, response.status)
            assert_equal("", response.body.to_s)
          end
        end
      end

      should "follow same-origin 307 and 308 redirects with the request body" do
        with_redirect_server do |port|
          [307, 308].each do |status|
            to = Danbooru::URL.escape("http://127.0.0.1:#{port}/echo")
            response = Danbooru::Http.post("http://127.0.0.1:#{port}/redirect?status=#{status}&to=#{to}", json: { key: "secret" })
            data = response.parse

            assert_equal(200, response.status)
            assert_equal("POST", data["method"])
            assert_equal('{"key":"secret"}', data["body"])
          end
        end
      end

      should "follow cross-origin 307 and 308 redirects when the request has no body" do
        with_redirect_server do |port|
          [307, 308].each do |status|
            to = Danbooru::URL.escape("http://localhost:#{port}/echo")
            http = Danbooru::Http.new.headers("X-Api-Key": "secret")
            response = http.get("http://127.0.0.1:#{port}/redirect?status=#{status}&to=#{to}")
            data = response.parse

            assert_equal(200, response.status)
            assert_equal("GET", data["method"])
            assert_nil(data.dig("headers", "x-api-key"))
          end
        end
      end
    end

    context "#redirect_url method" do
      should "follow redirects to the final URL" do
        assert_equal("http://www.google.com/", Danbooru::Http.redirect_url("http://google.com").to_s)
        assert_equal("https://www.google.com/", Danbooru::Http.redirect_url("https://google.com").to_s)

        assert_nil(Danbooru::Http.redirect_url("https://google.dne"))
      end

      should "escape URL params" do
        url = Danbooru::Http.redirect_url(httpbin_url("redirect-to"), method: "GET", params: { url: "https://example.com/?a=1&b=2" })
        assert_equal("https://example.com/?a=1&b=2", url.to_s)
      end

      should "return a usable URL when the Location header has unescaped UTF-8 characters" do
        with_scripted_server([302, { "Location" => "https://example.com/東方" }, ""]) do |url|
          redirect_url = Source::URL.parse(Danbooru::Http.redirect_url(url).to_s)

          assert_equal("https://example.com/東方", redirect_url.to_normalized_s)
          assert_equal(Encoding::UTF_8, redirect_url.to_normalized_s.encoding)
        end
      end
    end

    context "cache feature" do
      should "cache multiple requests to the same url" do
        http = Danbooru::Http.cache(1.hour)

        response1 = http.get(httpbin_url("uuid"))
        assert_equal(200, response1.status)

        response2 = http.get(httpbin_url("uuid"))
        assert_equal(200, response2.status)
        assert_equal(response2.to_s, response1.to_s)
      end

      should "return the status, headers, body, and uri of cached responses" do
        body = "a" * 10_000

        with_local_server(body, gzip: true, content_type: "text/plain") do |url|
          http = Danbooru::Http.cache(1.hour, key: "cached-response-test")
          response1 = http.get(url)
          response2 = http.get(url)

          assert_equal([200, body, "text/plain", url], [response1.status, response1.to_s, response1.mime_type, response1.uri.to_s])
          assert_equal([200, body, "text/plain", url], [response2.status, response2.to_s, response2.mime_type, response2.uri.to_s])
          assert_equal(response1.headers.to_h, response2.headers.to_h)
        end
      end

      should "keep the encoding of cached responses that aren't UTF-8" do
        body = "<p>日本語</p>".encode("Shift_JIS")

        with_scripted_server([200, { "Content-Type" => "text/html; charset=Shift_JIS" }, body]) do |url, requests|
          http = Danbooru::Http.cache(1.minute)

          assert_equal(body, http.get(url).body)
          assert_equal(body, http.get(url).body)
          assert_equal(Encoding::Shift_JIS, http.get(url).body.encoding)
          assert_equal(1, requests.size)
        end
      end

      should "not cache requests that time out" do
        slow_response = lambda do
          sleep 1.5
          [200, {}, "ok"]
        end

        with_scripted_server(slow_response) do |url|
          response = Danbooru::Http.timeout(1).cache(1.hour, key: "timeout-test").get(url)

          assert_equal(597, response.status)
          assert_nil(Cache.read("http:timeout-test"))
        end
      end

      should "not cache 4xx responses" do
        with_scripted_server([403, {}, ""], [429, {}, ""], [200, {}, "ok"]) do |url, requests|
          http = Danbooru::Http.cache(1.hour, key: "4xx-test")

          assert_equal(403, http.get(url).status)
          assert_equal(429, http.get(url).status)
          assert_equal(200, http.get(url).status)
          assert_equal(200, http.get(url).status)
          assert_equal(3, requests.size)
        end
      end

      should "return the stale response to other requests while the expired response is refetched" do
        http = Danbooru::Http.cache(1.minute, key: "race-condition-test", race_condition_ttl: 10.seconds)
        server_url = nil
        nested_response = nil

        refetched_response = lambda do
          nested_response = http.get(server_url).to_s
          [200, {}, "2"]
        end

        with_scripted_server([200, {}, "1"], refetched_response) do |url|
          server_url = url
          assert_equal("1", http.get(url).to_s)

          travel(61.seconds) do
            assert_equal("2", http.get(url).to_s)
            assert_equal("1", nested_response)
          end
        end
      end

      should "cache 3xx responses" do
        with_scripted_server([302, { "Location" => "https://example.com/" }, ""]) do |url, requests|
          http = Danbooru::Http.cache(1.hour, key: "3xx-test")

          assert_equal("https://example.com/", http.redirect_url(url).to_s)
          assert_equal("https://example.com/", http.redirect_url(url).to_s)
          assert_equal(1, requests.size)
        end
      end

      should "cache POST requests with different bodies separately" do
        with_scripted_server([200, {}, "1"], [200, {}, "2"], [200, {}, "3"]) do |url, requests|
          http = Danbooru::Http.cache(1.hour)

          assert_equal("1", http.post(url, form: { id: 1 }).to_s)
          assert_equal("2", http.post(url, form: { id: 2 }).to_s)
          assert_equal("3", http.post(url, json: { id: 1 }).to_s)
          assert_equal("1", http.post(url, form: { id: 1 }).to_s)
          assert_equal(3, requests.size)
        end
      end

      should "cache POST requests with binary bodies" do
        with_scripted_server([200, {}, "1"]) do |url, requests|
          http = Danbooru::Http.cache(1.hour)

          assert_equal("1", http.post(url, body: "\xFF\xFE".b).to_s)
          assert_equal("1", http.post(url, body: "\xFF\xFE".b).to_s)
          assert_equal(1, requests.size)
        end
      end

      should "not cache requests with multipart bodies" do
        with_scripted_server([200, {}, "1"], [200, {}, "2"]) do |url, requests|
          http = Danbooru::Http.cache(1.hour)

          assert_equal("1", http.post(url, form: { file: HTTP::FormData::Part.new("a") }).body)
          assert_equal("2", http.post(url, form: { file: HTTP::FormData::Part.new("a") }).body)
          assert_match(%r{multipart/form-data}, requests.first)
        end
      end

      should "cache 4xx responses if told to" do
        with_scripted_server([404, {}, ""]) do |url, requests|
          http = Danbooru::Http.cache(1.hour, key: "cache-if-test", if: ->(response) { response.status == 404 })

          assert_equal(404, http.get(url).status)
          assert_equal(404, http.get(url).status)
          assert_equal(1, requests.size)
        end
      end

      should "not cache responses that are too large" do
        with_local_server("a" * 10_000, gzip: true) do |url|
          response = Danbooru::Http.max_size(1_000).cache(1.hour, key: "too-large-test").get(url)

          assert_equal(595, response.status)
          assert_nil(Cache.read("http:too-large-test"))
        end
      end

      should "cache cookies correctly" do
        http = Danbooru::Http.cache(1.hour)

        resp1 = http.get(httpbin_url("cookies"))
        resp2 = http.get(httpbin_url("cookies/set?abc=1"))
        resp3 = http.get(httpbin_url("cookies/set?def=2"))
        resp4 = http.get(httpbin_url("cookies"))

        assert_equal(200, resp1.status)
        assert_equal(200, resp2.status)
        assert_equal(200, resp3.status)
        assert_equal(200, resp4.status)

        assert_equal({}, resp1.parse["cookies"].symbolize_keys)
        assert_equal({ abc: "1" }, resp2.parse["cookies"].symbolize_keys)
        assert_equal({ abc: "1", def: "2" }, resp3.parse["cookies"].symbolize_keys)
        assert_equal({ abc: "1", def: "2" }, resp4.parse["cookies"].symbolize_keys)
      end
    end

    context "retriable feature" do
      should "not retry if the Retry-After header is sent with a 2xx or 3xx response" do
        with_scripted_server([200, { "Retry-After" => "0" }, ""]) do |url, requests|
          response = Danbooru::Http.use(:retriable).get(url)

          assert_equal(200, response.status)
          assert_equal(1, requests.size)
        end
      end

      should "retry after the max_delay if the server returns a 429 error with no Retry-After header" do
        with_scripted_server([429, {}, ""], [200, {}, ""]) do |url|
          duration = Benchmark.realtime do
            response = Danbooru::Http.use(retriable: { max_delay: 1.second }).get(url)
            assert_equal(200, response.status)
          end

          assert_includes(1.0...2.0, duration)
        end
      end

      should "retry immediately if the request times out" do
        slow_response = lambda do
          sleep 1.5
          [200, {}, ""]
        end

        with_scripted_server(slow_response, [200, {}, ""]) do |url|
          response = Danbooru::Http.timeout(1).use(:retriable).get(url)

          assert_equal(200, response.status)
        end
      end

      should "retry immediately if the connection fails" do
        with_scripted_server(:close, [200, {}, ""]) do |url|
          response = Danbooru::Http.use(:retriable).get(url)

          assert_equal(200, response.status)
        end
      end

      should "return a 597 error if the request keeps timing out" do
        DanbooruLogger.expects(:info).with(regexp_matches(/Retrying .* status=597/)).twice

        response = Danbooru::Http.timeout(1).use(:retriable).get(httpbin_url("delay/5"))
        assert_equal(597, response.status)
      end

      should "retry if the Retry-After header is an integer" do
        with_scripted_server([429, { "Retry-After" => "1" }, ""], [200, {}, ""]) do |url|
          response = Danbooru::Http.use(:retriable).get(url)
          assert_equal(200, response.status)
        end
      end

      should "retry immediately if the Retry-After header is an invalid date" do
        with_scripted_server([429, { "Retry-After" => "Mon, 99 Jan 2026 00:00:00 GMT" }, ""], [200, {}, ""]) do |url|
          response = Danbooru::Http.use(:retriable).get(url)
          assert_equal(200, response.status)
        end
      end

      should "retry if the Retry-After header is a date" do
        with_scripted_server([429, { "Retry-After" => 2.seconds.from_now.httpdate }, ""], [200, {}, ""]) do |url|
          response = Danbooru::Http.use(:retriable).get(url)
          assert_equal(200, response.status)
        end
      end
    end

    context "spoof referrer feature" do
      should "spoof the referer" do
        response = Danbooru::Http.use(:spoof_referrer).get(httpbin_url("anything"))

        assert_equal(200, response.status)
        assert_equal([httpbin_url("anything")], response.parse.dig("headers", "Referer"))
      end
    end

    context "unpolish cloudflare feature" do
      should "return the original image for polished images" do
        skip if ENV["DANBOORU_SKIP_EXTRACTOR_TESTS"].present?

        url = "https://cdnb.artstation.com/p/assets/images/images/025/273/307/4k/atey-ghailan-a-sage-keyart-s-ch-04-outlined-1.jpg?1585246642"
        response = Danbooru::Http.use(:unpolish_cloudflare).get(url)

        assert_equal(200, response.status.to_i)
        assert_equal("622784", response.headers["Content-Length"])
      end
    end

    context "public_only feature" do
      should "fail if the DNS server doesn't respond within the timeout" do
        server = UDPSocket.new.tap { |socket| socket.bind("127.0.0.1", 0) }
        dns = Resolv::DNS.new(nameserver_port: [["127.0.0.1", server.addr[1]]]).tap { |resolver| resolver.timeouts = 3 }

        stub_const(Resolv, :DefaultResolver, Resolv.new([dns])) do
          response = Danbooru::Http.public_only.timeout(0.5).get("http://example.com")
          assert_equal(597, response.status)
        end
      ensure
        server.close
      end

      should "disallow connections to non-public IPs" do
        response = Danbooru::Http.public_only.get("http://127.0.0.1/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://127.0.0.1./foo.txt")
        assert_includes([591, 598], response.status.to_i) # `127.0.0.1.` is a domain name; some DNS servers resolve it to 127.0.0.1 and some fail

        response = Danbooru::Http.public_only.get("http://0.0.0.0/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://attacker.com@127.0.0.1/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://127.0.0.1.nip.io/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://[::ffff:7f00:1]/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://192.0.0.192/foo.txt")
        assert_equal(591, response.status)
      end

      should "disallow connections to IPv6 addresses that tunnel to IPv4 addresses" do
        response = Danbooru::Http.public_only.get("http://[2001:0:4136:e378:8000:63bf:3fff:fdd2]/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://[2002:7f00:1::]/foo.txt")
        assert_equal(591, response.status)

        response = Danbooru::Http.public_only.get("http://[64:ff9b::7f00:1]/foo.txt")
        assert_equal(591, response.status)
      end

      should "not raise an exception if the domain doesn't exist" do
        response = Danbooru::Http.public_only.get("http://google.dne")

        assert_equal(598, response.status)
      end
    end

    context "#download method" do
      should "download files" do
        response, file = Danbooru::Http.download_media(httpbin_url("bytes/1000"))

        assert_equal(200, response.status)
        assert_equal(1000, file.size)
      end

      should "follow redirects when downloading files" do
        response, file = Danbooru::Http.download_media(httpbin_url("/redirect-to?url=#{httpbin_url("bytes/1000")}"))

        assert_equal(200, response.status)
        assert_equal(1000, file.size)
      end

      should "fail if the url points to a private IP" do
        error = assert_raises(Danbooru::Http::DownloadError) do
          Danbooru::Http.public_only.download_media("https://127.0.0.1.nip.io")
        end

        assert_equal("Couldn't download the file from 127.0.0.1.nip.io (connection failed)", error.message)
      end

      should "give the same reason for a domain that doesn't exist as for a private IP" do
        error = assert_raises(Danbooru::Http::DownloadError) do
          Danbooru::Http.public_only.download_media("http://google.dne")
        end

        assert_equal("Couldn't download the file from google.dne (connection failed)", error.message)
      end

      should "fail if the url redirects to a private IP" do
        assert_raises(Danbooru::Http::DownloadError) do
          Danbooru::Http.public_only.download_media(httpbin_url("redirect-to?url=https://127.0.0.1.nip.io"))
        end
      end

      should "fail if a download is too large" do
        assert_raises(Danbooru::Http::FileTooLargeError) do
          Danbooru::Http.max_size(500).download_media(httpbin_url("bytes/1000"))
        end
      end

      should "fail if a streaming download is too large" do
        assert_raises(Danbooru::Http::FileTooLargeError) do
          Danbooru::Http.max_size(500).download_media(httpbin_url("stream-bytes/1000"))
        end
      end

      should "delete the temp file if the download fails" do
        file = Danbooru::Tempfile.new
        path = file.path

        assert_raises(Danbooru::Http::FileTooLargeError) do
          Danbooru::Http.max_size(500).download_media(httpbin_url("stream-bytes/1000"), file: file)
        end

        assert_equal(false, File.exist?(path))
      end

      should "include the response in the error if the server returns an error" do
        error = assert_raises(Danbooru::Http::DownloadError) do
          Danbooru::Http.download_media(httpbin_url("status/403"))
        end

        assert_equal(403, error.response.status)
        assert_equal("Couldn't download the file from #{URI.parse(httpbin_url).host} (403 Forbidden)", error.message)
      end

      should "delete the temp file if the server returns an error" do
        file = Danbooru::Tempfile.new
        path = file.path

        assert_raises(Danbooru::Http::DownloadError) do
          Danbooru::Http.download_media(httpbin_url("status/404"), file: file)
        end

        assert_equal(false, File.exist?(path))
      end

      should "fail if a gzipped download can't be decompressed" do
        with_scripted_server([200, { "Content-Encoding" => "gzip", "Content-Type" => "image/png" }, "not gzip"]) do |url|
          assert_raises(Danbooru::Http::DecompressionError) do
            Danbooru::Http.download_media(url)
          end
        end
      end

      should "fail if a gzipped download is too large after decompression" do
        with_local_server("a" * 10_000_000, gzip: true, content_type: "image/png") do |url|
          assert_raises(Danbooru::Http::FileTooLargeError) do
            Danbooru::Http.max_size(1_000_000).download_media(url)
          end
        end
      end
    end
  end
end
