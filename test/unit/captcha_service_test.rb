require "test_helper"

class CaptchaServiceTest < ActiveSupport::TestCase
  context "CaptchaService" do
    setup do
      @captcha = CaptchaService.new(site_key: "site_key", secret_key: "secret_key")
      @request = ActionDispatch::Request.new(Rack::MockRequest.env_for("https://danbooru.donmai.us/session?cf-turnstile-response=token"))
    end

    context "#verify_request!" do
      should "allow captchas solved on the same site" do
        @captcha.http.stubs(:parsed_post).returns({ "success" => true, "error-codes" => [], "hostname" => "danbooru.donmai.us" })

        assert_equal(true, @captcha.verify_request!(@request))
      end

      should "not allow captchas solved on a different site" do
        @captcha.http.stubs(:parsed_post).returns({ "success" => true, "error-codes" => [], "hostname" => "example.com" })

        error = assert_raises(CaptchaService::Error) { @captcha.verify_request!(@request) }
        assert_equal("Captcha was solved on a different site (example.com)", error.message)
      end

      should "not allow captchas without a hostname" do
        @captcha.http.stubs(:parsed_post).returns({ "success" => true, "error-codes" => [] })

        assert_raises(CaptchaService::Error) { @captcha.verify_request!(@request) }
      end

      should "allow captchas solved with Cloudflare's test keys" do
        @captcha.http.stubs(:parsed_post).returns({ "success" => true, "error-codes" => [], "hostname" => "example.com", "metadata" => { "result_with_testing_key" => true }})

        assert_equal(true, @captcha.verify_request!(@request))
      end

      should "not allow failed captchas" do
        @captcha.http.stubs(:parsed_post).returns({ "success" => false, "error-codes" => ["invalid-input-response"] })

        error = assert_raises(CaptchaService::Error) { @captcha.verify_request!(@request) }
        assert_equal("Missing or invalid captcha (invalid-input-response)", error.message)
      end

      should "allow requests when the captcha service fails" do
        @captcha.http.stubs(:parsed_post).returns(nil)

        assert_equal(true, @captcha.verify_request!(@request))
      end
    end
  end
end
