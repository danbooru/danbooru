require "test_helper"

class CSPReportsControllerTest < ActionDispatch::IntegrationTest
  context "The CSP reports controller" do
    context "create action" do
      setup do
        @log = StringIO.new
        @logger = Logger.new(@log)
        Rails.logger.broadcast_to(@logger)
      end

      teardown do
        Rails.logger.stop_broadcasting_to(@logger)
      end

      should "log reports sent with report-uri" do
        report = { "csp-report": { "document-uri": "https://danbooru.donmai.us/posts", "violated-directive": "script-src-elem", "blocked-uri": "inline", "script-sample": "alert(1)\nalert(2)" }}

        post csp_reports_path, params: report.to_json, headers: { "Content-Type": "application/csp-report" }

        assert_response 204
        assert_includes(@log.string, "Content-Security-Policy violation: #{report.to_json}")
      end

      should "log reports sent with report-to" do
        report = [{ type: "csp-violation", url: "https://danbooru.donmai.us/posts", body: { effectiveDirective: "img-src", blockedURL: "https://example.com/image.jpg" }}]

        post csp_reports_path, params: report.to_json, headers: { "Content-Type": "application/reports+json" }

        assert_response 204
        assert_includes(@log.string, "Content-Security-Policy violation: #{report.to_json}")
      end

      should "accept reports that aren't in the expected format" do
        post csp_reports_path, params: { "csp-report": ["a"] }.to_json, headers: { "Content-Type": "application/csp-report" }
        assert_response 204

        post csp_reports_path, params: { "csp-report": 1 }.to_json, headers: { "Content-Type": "application/csp-report" }
        assert_response 204

        post csp_reports_path, params: "null", headers: { "Content-Type": "application/csp-report" }
        assert_response 204
      end

      should "not overwrite the session cookie" do
        # A report sent with a stale session cookie could log the user out if it finished after they logged in.
        get login_path
        assert_not_nil(cookies[Danbooru.config.session_cookie_name])

        post csp_reports_path, params: { "csp-report": { "blocked-uri": "inline" }}.to_json, headers: { "Content-Type": "application/csp-report" }

        assert_response 204
        assert_nil(response.headers["Set-Cookie"].to_s[/#{Danbooru.config.session_cookie_name}=/])
      end

      should "accept reports from IP banned users" do
        create(:ip_ban, category: :full, ip_addr: "1.2.3.4")
        post csp_reports_path, params: { "csp-report": { "blocked-uri": "inline" }}.to_json, headers: { "Content-Type": "application/csp-report", "REMOTE_ADDR": "1.2.3.4" }

        assert_response 204
      end

      should "reject invalid reports" do
        post csp_reports_path, params: "not json", headers: { "Content-Type": "application/csp-report" }

        assert_response 400
      end

      should "reject oversized reports" do
        report = { "csp-report": { "blocked-uri": "https://example.com/#{"a" * 20.kilobytes}" }}

        post csp_reports_path, params: report.to_json, headers: { "Content-Type": "application/csp-report" }

        assert_response 400
      end
    end
  end
end
