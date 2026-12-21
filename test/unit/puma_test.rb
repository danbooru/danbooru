require "test_helper"

require "socket"
require "timeout"

class PumaTest < ActiveSupport::TestCase
  self.use_vcr = false

  context "Puma boot" do
    should "serve /up in single mode" do
      spawn_server(PUMA_WORKERS: 0) do |uri|
        response = Danbooru::Http.get("#{uri}/up")

        assert_equal(204, response.status.to_i)
      end
    end

    should "fail to boot when given invalid options" do
      error = assert_raises(RuntimeError) do
        spawn_server(PUMA_PORT: -1)
      end

      assert_match(/\Aserver exited unexpectedly\n\nServer log:\n.*InvalidURIError/m, error.message)
    end
  end

  context "Puma metrics" do
    should "serve /up and report Puma stats for the master and each worker in cluster mode" do
      # Eager load like production does, so forking workers from a fully loaded app is tested.
      spawn_server(PUMA_WORKERS: 2, EAGER_LOAD: 1) do |uri|
        assert_equal(204, Danbooru::Http.get("#{uri}/up").status.to_i)

        metrics = wait_for_worker_metrics(uri)

        assert_match(/^puma_workers\{worker="master"\} 2$/, metrics)
        assert_match(/^puma_last_checkin\{worker="0"\} \d+$/, metrics)
        assert_match(/^puma_last_checkin\{worker="1"\} \d+$/, metrics)
        assert_match(/^puma_max_threads\{worker="0"\} \d+$/, metrics)
        assert_match(/^puma_max_threads\{worker="1"\} \d+$/, metrics)
      end
    end

    should "keep reporting stats after another cluster-mode instance shuts down" do
      spawn_server(PUMA_WORKERS: 2) do |uri|
        wait_for_worker_metrics(uri)
        spawn_server(PUMA_WORKERS: 2) { |other_uri| wait_for_worker_metrics(other_uri) }

        metrics = wait_for_worker_metrics(uri)
        assert_match(/^puma_workers\{worker="master"\} 2$/, metrics)
      end
    end

    should "report partial stats for workers that haven't sent their first status update yet" do
      now = Time.now.utc.iso8601
      Puma.stubs(:stats_hash).returns({
        started_at: now,
        workers: 2,
        worker_status: [
          { index: 0, started_at: now, last_checkin: now, last_status: { backlog: 0, running: 5, pool_capacity: 5, max_threads: 5, requests_count: 10 }},
          { index: 1, started_at: now, last_checkin: now, last_status: {}},
        ],
      })

      application_metrics = ApplicationMetrics.new
      application_metrics.puma_worker_id = "master"
      metrics = application_metrics.update_process_metrics.to_prom

      assert_match(/^puma_workers\{worker="master"\} 2$/, metrics)
      assert_match(/^puma_max_threads\{worker="0"\} 5$/, metrics)
      assert_match(/^puma_last_checkin\{worker="1"\} \d+$/, metrics)
      assert_no_match(/^puma_max_threads\{worker="1"\}/, metrics)
    end
  end

  context "Puma/Rack server limits" do
    should "reject request bodies that are too large" do
      spawn_server(DANBOORU_MAX_FILE_SIZE: 1024) do |uri|
        assert_equal(400, request_status(:get, uri, form: { q: "a" * 1022 })) # XXX GET requests with a body are rejected in `check_get_body` in application_controller.rb
        assert_equal(413, request_status(:get, uri, form: { q: "a" * 1024 }))
        assert_equal(200, request_status(:post, uri, form: { q: "a" * 1022 }))
        assert_equal(413, request_status(:post, uri, form: { q: "a" * 1024 }))
      end
    end

    should "reject query strings, urlencoded form bodies, and JSON request bodies that are too large" do
      spawn_server(RACK_QUERY_PARSER_BYTESIZE_LIMIT: 1024) do |uri|
        assert_equal(200, request_status(:get, uri, params: { q: "a" * 1022 }))
        assert_equal(400, request_status(:get, uri, params: { q: "a" * 1024 }))
        assert_equal(200, request_status(:post, uri, form: { q: "a" * 1022 }))
        assert_equal(400, request_status(:post, uri, form: { q: "a" * 1024 }))
        assert_equal(200, request_status(:post, uri, headers: { "Content-Type" => "application/json" }, body: %({"q":"#{"a" * 1000}"})))
        assert_equal(400, request_status(:post, uri, headers: { "Content-Type" => "application/json" }, body: %({"q":"#{"a" * 1024}"})))
      end
    end

    should "reject query strings, urlencoded form bodies, and JSON request bodies with too many parameters" do
      spawn_server(RACK_QUERY_PARSER_PARAMS_LIMIT: 2) do |uri|
        assert_equal(200, request_status(:get, uri, params: { a: 1, b: 2 }))
        assert_equal(400, request_status(:get, uri, params: { a: 1, b: 2, c: 3 }))
        assert_equal(200, request_status(:post, uri, form: { a: 1, b: 2 }))
        assert_equal(400, request_status(:post, uri, form: { a: 1, b: 2, c: 3 }))
        assert_equal(200, request_status(:post, uri, json: { a: 1, b: 2 }))
        assert_equal(400, request_status(:post, uri, json: { a: 1, b: 2, c: 3 }))
        assert_equal(200, request_status(:post, uri, json: { a: { b: 1 }}))
        assert_equal(400, request_status(:post, uri, json: { a: { b: 1, c: 2 }}))
        assert_equal(400, request_status(:post, uri, json: { a: { b: 1 }, c: 2 }))
        assert_equal(200, request_status(:post, uri, json: { a: [1] }))
        assert_equal(400, request_status(:post, uri, json: { a: [1, 2] }))
        assert_equal(200, request_status(:post, uri, json: [1, 2]))
        assert_equal(400, request_status(:post, uri, json: [1, 2, 3]))
        assert_equal(200, request_status(:post, uri, json: [[], []]))
        assert_equal(400, request_status(:post, uri, json: [[], [], []]))
        assert_equal(400, request_status(:post, uri, json: { a: [1, 2], b: false }))
      end
    end

    should "reject query strings, urlencoded form bodies, and JSON request bodies with too deeply-nested parameters" do
      spawn_server(RACK_PARAM_DEPTH_LIMIT: 2) do |uri|
        assert_equal(200, request_status(:get, uri, params: { "a[b][c]" => 1 }))
        assert_equal(400, request_status(:get, uri, params: { "a[b][c][d]" => 1 }))
        assert_equal(200, request_status(:post, uri, form: { "a[b][c]" => 1 }))
        assert_equal(400, request_status(:post, uri, form: { "a[b][c][d]" => 1 }))
        assert_equal(200, request_status(:post, uri, json: { a: { b: { c: 1 }}}))
        assert_equal(400, request_status(:post, uri, json: { a: { b: { c: { d: 1 }}}}))
        assert_equal(200, request_status(:post, uri, json: { a: [{ b: 1 }] }))
        assert_equal(400, request_status(:post, uri, json: { a: [{ b: [1] }] }))
      end
    end

    should "reject malformed JSON request bodies" do
      spawn_server do |uri|
        assert_equal(200, request_status(:post, uri, headers: { "Content-Type" => "application/json" }, body: '{"a": 1}'))
        assert_equal(400, request_status(:post, uri, headers: { "Content-Type" => "application/json" }, body: '{"a": '))
      end
    end

    should "reject multipart forms with too many files" do
      spawn_server(RACK_MULTIPART_FILE_LIMIT: 2) do |uri|
        files2 = 2.times.to_h { |i| [:"file#{i}", StringIO.new("a")] }
        files3 = 3.times.to_h { |i| [:"file#{i}", StringIO.new("a")] }

        assert_equal(200, request_status(:post, uri, form: files2))

        response = Danbooru::Http.post("#{uri}/posts", form: files3)
        assert_equal(400, response.status.to_i)
        assert_match(/Invalid request parameters: Maximum file multiparts in content reached/, response.to_s)
      end
    end

    should "reject multipart forms with too many non-file parameters" do
      spawn_server(RACK_MULTIPART_TOTAL_PART_LIMIT: 2) do |uri|
        # The file makes the form a multipart form, and counts as one of the parts.
        parts2 = { part0: "a", file: StringIO.new("a") }
        parts3 = { part0: "a", part1: "a", file: StringIO.new("a") }

        assert_equal(200, request_status(:post, uri, form: parts2))
        assert_equal(400, request_status(:post, uri, form: parts3))
      end
    end

    should "reject multipart forms with too much non-file data" do
      spawn_server(RACK_MULTIPART_BUFFERED_UPLOAD_BYTESIZE_LIMIT: 1024) do |uri|
        # The limit includes the headers of every part, including the file's.
        assert_equal(200, request_status(:post, uri, form: { q: "a" * 850, file: StringIO.new("") }))
        assert_equal(400, request_status(:post, uri, form: { q: "a" * 1024, file: StringIO.new("") }))
      end
    end

    should "reject URLs that are too long" do
      spawn_server do |uri|
        assert_equal(200, request_status(:get, uri, params: { q: "a" * 1024 * 9 }))
        assert_equal(400, request_status(:get, uri, params: { q: "a" * 1024 * 10 }))
        assert_equal(200, request_status(:post, uri, params: { q: "a" * 1024 * 9 }))
        assert_equal(400, request_status(:post, uri, params: { q: "a" * 1024 * 10 }))
      end
    end

    should "reject requests with too many headers" do
      spawn_server do |uri|
        assert_equal(200, request_status(:get, uri, headers: 110.times.to_h { |i| ["X-#{i}", "a" * 1024] }))
        assert_equal(400, request_status(:get, uri, headers: 112.times.to_h { |i| ["X-#{i}", "a" * 1024] }))
      end
    end

    should "reject requests with an invalid Accept or Content-Type header" do
      spawn_server(CONSIDER_ALL_REQUESTS_LOCAL: false) do |uri|
        assert_equal(406, request_status(:get, uri, headers: { "Accept" => "text/html,image/" }))
        assert_equal(406, request_status(:post, uri, headers: { "Content-Type" => "foo" }, body: "a"))

        response = Danbooru::Http.post("#{uri}/posts", headers: { "Content-Type" => "foo" }, body: "a")
        assert_match(/is not a valid MIME type/, response.to_s)
      end
    end

    should "reject malformed query strings and urlencoded form bodies" do
      spawn_server(CONSIDER_ALL_REQUESTS_LOCAL: false) do |uri|
        # Send the URL over a raw socket, because HTTP clients escape the bare `%`.
        response = TCPSocket.open("localhost", URI.parse(uri).port) do |socket|
          socket.write("GET /posts.json?tags=nylon_(nylon_100%) HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
          socket.read
        end

        assert_match(%r{\AHTTP/1\.1 400 }, response)
        assert_match(%r{^content-type: application/json; charset=utf-8\r$}, response)
        assert_match(/"message":"Invalid query parameters: invalid %-encoding \(nylon_\(nylon_100%\)\)"/, response)

        assert_equal(400, request_status(:post, uri, headers: { "Content-Type" => "application/x-www-form-urlencoded" }, body: "tags=100%"))
        assert_equal(400, request_status(:get, uri, params: { "a" => 1, "a[b]" => 2 }))
      end
    end

    should "reject requests with an unsupported HTTP method" do
      spawn_server(CONSIDER_ALL_REQUESTS_LOCAL: false) do |uri|
        response = Danbooru::Http.post("#{uri}/posts", headers: { "X-Http-Method-Override" => "LINK" })
        assert_equal(405, response.status.to_i)
        assert_equal("GET, HEAD, POST, PUT, PATCH, DELETE", response.headers["Allow"])
        assert_match(/The HTTP method isn&#39;t supported/, response.to_s)

        response = TCPSocket.open("localhost", URI.parse(uri).port) do |socket|
          socket.write("FOO /posts HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n")
          socket.read
        end

        assert_match(%r{\AHTTP/1\.1 501 }, response)
        assert_match(/\r\n\r\nNot implemented: the HTTP method or Transfer-Encoding isn't supported\.\n\z/, response)
      end
    end

    should "reject HTTP/1.1 requests without a Host header" do
      spawn_server do |uri|
        response = TCPSocket.open("localhost", URI.parse(uri).port) do |socket|
          socket.write("GET /up HTTP/1.1\r\nConnection: close\r\n\r\n")
          socket.read
        end

        assert_match(%r{\AHTTP/1\.1 400 }, response)
        assert_match(/\r\n\r\nBad request: the HTTP request is malformed, or the URL or headers are too large\.\n\z/, response)
      end
    end

    should "reject requests with an unsupported HTTP version" do
      spawn_server do |uri|
        response = TCPSocket.open("localhost", URI.parse(uri).port) do |socket|
          socket.write("GET /up HTTP/2.0\r\nHost: localhost\r\nConnection: close\r\n\r\n")
          socket.read
        end

        assert_match(%r{\AHTTP/1\.1 505 }, response)
        assert_match(/\r\n\r\nThe HTTP version isn't supported\.\n\z/, response)
      end
    end
  end

  def spawn_server(**env)
    log_file = Danbooru::Tempfile.new("danbooru-puma-test-")
    env = {
      PUMA_PORT: 0, # Let the OS pick a free port, so parallel tests can't take it before the server starts.
      PUMA_WORKERS: 0,
      **env,
    }.stringify_keys.transform_values(&:to_s)

    pid = Process.spawn(env, *%w[bin/rails server --no-daemon], chdir: Rails.root.to_s, out: log_file.path, err: log_file.path)

    begin
      uri = wait_for_server(log_file, pid)
    rescue StandardError => e
      raise e.class, "#{e.message}\n\nServer log:\n#{File.read(log_file.path)}"
    end

    yield(uri) if block_given?
  ensure
    log_file&.close

    if process_running?(pid)
      Process.kill("TERM", pid)
      Timeout.timeout(5) { Process.wait(pid) }
    end
  end

  def request_status(verb, uri, headers: {}, **options)
    headers = { "Accept" => "application/json", "X-Http-Method-Override" => "GET", **headers }
    Danbooru::Http.public_send(verb, "#{uri}/posts", headers: headers, **options).status.to_i
  end

  # Waits for the server to start and returns its URL.
  def wait_for_server(log_file, pid)
    Timeout.timeout(30) do
      loop do
        raise "server exited unexpectedly" unless process_running?(pid)

        # * Listening on http://0.0.0.0:42433
        port = File.read(log_file.path)[%r{Listening on http://\S+:(\d+)\n}, 1]
        uri = "http://localhost:#{port}"
        return uri if port && Danbooru::Http.timeout(1).get("#{uri}/up").status.to_i == 204

        sleep 0.1
      end
    end
  end

  # Waits for every worker to finish booting and send its first status update to the master.
  def wait_for_worker_metrics(uri)
    Timeout.timeout(30) do
      loop do
        body = Danbooru::Http.get("#{uri}/metrics/instance").to_s
        return body if body.match?(/^puma_max_threads\{worker="1"\} \d+$/)

        sleep 0.1
      end
    end
  end

  def process_running?(pid)
    pid && Process.waitpid(pid, Process::WNOHANG).nil?
  rescue Errno::ECHILD
    false
  end
end
