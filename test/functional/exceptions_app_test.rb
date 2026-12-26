require "test_helper"
require "puma/thread_pool"

class ExceptionsAppTest < ActionDispatch::IntegrationTest
  context "An exception not handled by ApplicationController" do
    setup do
      # Render errors the way production does. The test environment shows detailed error pages, or raises in the test.
      @env_config = Rails.application.env_config.slice("action_dispatch.show_exceptions", "action_dispatch.show_detailed_exceptions")
      Rails.application.env_config.merge!("action_dispatch.show_exceptions" => :all, "action_dispatch.show_detailed_exceptions" => false)
    end

    teardown do
      Rails.application.env_config.merge!(@env_config)
    end

    should "return 400 for malformed query params" do
      get "/posts?tags=100%"

      assert_response 400
      assert_equal("text/html", response.media_type)
      assert_match(/Invalid query parameters: invalid %-encoding \(100%\)/, response.body)
    end

    should "return 400 in JSON for malformed query params on a .json URL" do
      get "/posts.json?tags=nylon_(nylon_100%)"

      assert_response 400
      assert_equal("application/json", response.media_type)
      assert_equal("ActionController::BadRequest", response.parsed_body["error"])
      assert_equal("Invalid query parameters: invalid %-encoding (nylon_(nylon_100%))", response.parsed_body["message"])
      assert_equal([], response.parsed_body["backtrace"])
    end

    should "escape and shorten malformed params in the error message" do
      post "/posts", params: "tags=<script>#{"a" * 1000}%", headers: { "Content-Type" => "application/x-www-form-urlencoded" }

      assert_response 400
      assert_match(/&lt;script&gt;a+\.\.\.</, response.body)
      assert_no_match(/<script>/, response.body)
      assert_operator(response.body.size, :<, 1000)
    end

    should "return 400 for malformed query params on a redirect route, a missing page, and a path with a null byte" do
      get "/tag?name=100%"
      assert_response 400

      get "/nope?x=100%"
      assert_response 400

      get "/wiki_pages/a%00?x=100%"
      assert_response 400
    end

    should "return 400 for a path that isn't valid UTF-8" do
      get "/nope%ff.json"

      assert_response 400
      assert_equal("ActionController::BadRequest", response.parsed_body["error"])
    end

    should "include the default security headers and a CSP that blocks everything" do
      get "/posts?tags=100%"

      assert_response 400
      assert_equal("text/html; charset=utf-8", response.headers["Content-Type"])
      assert_equal("nosniff", response.headers["X-Content-Type-Options"])
      assert_equal("strict-origin-when-cross-origin", response.headers["Referrer-Policy"])
      assert_equal("default-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'", response.headers["Content-Security-Policy"])
    end

    should "not cache the error page" do
      get "/posts?tags=100%"

      assert_response 400
      assert_equal("no-store", response.headers["Cache-Control"])
    end

    should "return 400 for malformed query params in a HEAD request" do
      head "/posts.json?tags=100%"

      assert_response 400
      assert_equal("application/json", response.media_type)
    end

    should "return 400 in HTML for malformed query params on a URL with an unknown extension" do
      get "/posts.foo?tags=100%"

      assert_response 400
      assert_equal("text/html", response.media_type)
    end

    should "return 400 for malformed form params" do
      post "/posts.json", params: "tags=100%", headers: { "Content-Type" => "application/x-www-form-urlencoded" }

      assert_response 400
      assert_equal("Invalid request parameters: invalid %-encoding (100%)", response.parsed_body["message"])
    end

    should "return 400 in JSON for malformed params that contain non-ASCII or invalid UTF-8 characters" do
      post "/posts.json", params: "tags=é%".b, headers: { "Content-Type" => "application/x-www-form-urlencoded" }
      assert_response 400
      assert_equal("Invalid request parameters: invalid %-encoding (é%)", response.parsed_body["message"])

      post "/posts.json", params: "tags=\xFF%".b, headers: { "Content-Type" => "application/x-www-form-urlencoded" }
      assert_response 400
      assert_equal("Invalid request parameters: invalid %-encoding (�%)", response.parsed_body["message"])
    end

    should "return 400 for a malformed multipart form" do
      post "/posts.json", params: "x", headers: { "Content-Type" => "multipart/form-data; boundary=#{"a" * 100}" }

      assert_response 400
      assert_equal("Invalid request parameters: multipart boundary size too large (100 characters)", response.parsed_body["message"])
    end

    should "return 400 for a truncated multipart form" do
      post "/posts.json", params: "--abc\r\nContent-Disposition: form-data; name=\"tags\"\r\n\r\ntouhou", headers: { "Content-Type" => "multipart/form-data; boundary=abc" }

      assert_response 400
      assert_equal("Invalid request parameters: the multipart form data is empty or incomplete", response.parsed_body["message"])
    end

    should "return 400 for a multipart filename in an encoding that isn't ASCII-compatible" do
      post "/posts.json", params: "--abc\r\nContent-Disposition: form-data; name=\"file\"; filename*=UTF-16LE''x.jpg\r\n\r\nx\r\n--abc--\r\n", headers: { "Content-Type" => "multipart/form-data; boundary=abc" }

      assert_response 400
      assert_equal("Invalid request parameters: multipart filenames must use an ASCII-compatible encoding, like UTF-8", response.parsed_body["message"])
    end

    should "return 400 for a multipart form with a Content-Disposition header without parameters" do
      post "/posts.json", params: "--abc\r\nContent-Disposition: form-data\r\n\r\nx\r\n--abc--\r\n", headers: { "Content-Type" => "multipart/form-data; boundary=abc" }

      assert_response 400
      assert_equal("Invalid request parameters: multipart Content-Disposition header has no parameters", response.parsed_body["message"])
    end

    should "return 405 for an unsupported HTTP method" do
      post posts_path(format: :json), headers: { "X-Http-Method-Override" => "LINK" }

      assert_response 405
      assert_equal("GET, HEAD, POST, PUT, PATCH, DELETE", response.headers["Allow"])
      assert_equal("The HTTP method isn't supported", response.parsed_body["message"])
    end

    should "return 406 for an invalid Accept header" do
      get posts_path, headers: { "Accept" => "text/html,image/" }

      assert_response 406
      assert_equal("text/html", response.media_type)
      assert_match(/is not a valid MIME type/, response.body)
    end

    should "return 406 in JSON for an invalid Content-Type header on a .json URL" do
      get posts_path(format: :json), headers: { "Content-Type" => "foo" }

      assert_response 406
      assert_equal(false, response.parsed_body["success"])
      assert_equal("ActionDispatch::Http::MimeNegotiation::InvalidType", response.parsed_body["error"])
    end

    should "return 406 in XML for an invalid Content-Type header on a .xml URL" do
      get posts_path(format: :xml), headers: { "Content-Type" => "foo" }

      assert_response 406
      assert_equal("application/xml", response.media_type)
      assert_equal("ActionDispatch::Http::MimeNegotiation::InvalidType", response.parsed_body.at("result/error").text)
    end

    should "return 400 when a middleware raises an error for conflicting IP headers" do
      Rack::MethodOverride.any_instance.stubs(:call).raises(ActionDispatch::RemoteIp::IpSpoofAttackError)
      get posts_path(format: :json)

      assert_response 400
      assert_equal("ActionDispatch::RemoteIp::IpSpoofAttackError", response.parsed_body["error"])
      assert_equal("The Client-IP, Forwarded, and X-Forwarded-For headers don't match", response.parsed_body["message"])
    end

    should "return 503 when Puma shuts down during a request" do
      Rack::MethodOverride.any_instance.stubs(:call).raises(Puma::ThreadPool::ForceShutdown)
      get posts_path(format: :json)

      assert_response 503
      assert_equal("The server is restarting. Try again later", response.parsed_body["message"])
    end

    should "return 500 when a request times out in a middleware" do
      Rack::MethodOverride.any_instance.stubs(:call).raises(Rack::Timeout::RequestTimeoutError.new({}))
      get posts_path(format: :json)

      assert_response 500
      assert_equal("Your request took too long to complete and was canceled", response.parsed_body["message"])
    end

    should "return 500 without the exception message when a middleware fails" do
      Rack::MethodOverride.any_instance.stubs(:call).raises(RuntimeError, "secret")
      get posts_path(format: :json)

      assert_response 500
      assert_equal("RuntimeError", response.parsed_body["error"])
      assert_equal("An unexpected error has occurred", response.parsed_body["message"])
    end

    should "return 500 with the backtrace, but not the exception message, when rendering the error page fails" do
      PostsController.any_instance.stubs(:index).raises(RuntimeError, "first error")
      PostsController.any_instance.stubs(:render_error_page).raises(NoMethodError, "second error")

      get posts_path

      assert_response 500
      assert_equal("text/html", response.media_type)
      assert_match(/NoMethodError/, response.body)
      assert_match(%r{<pre>app/controllers/application_controller\.rb}, response.body)
      assert_no_match(/second error/, response.body)
    end
  end
end
