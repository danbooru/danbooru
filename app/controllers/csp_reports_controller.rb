# frozen_string_literal: true

# Receives Content-Security-Policy violation reports sent by browsers and logs them.
#
# @see config/initializers/content_security_policy.rb
# @see https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/report-uri
class CSPReportsController < ApplicationController
  MAX_REPORT_SIZE = 10.kilobytes

  skip_forgery_protection

  # Don't send back the session cookie. A report sent right before logging in could otherwise overwrite the new login
  # cookie if it finished last.
  anonymous_only

  # Allow IP-banned users to still submit CSP reports.
  skip_before_action :ip_ban_check

  def create
    authorize nil, policy_class: CSPReportPolicy

    report = JSON.parse(request.body.read(MAX_REPORT_SIZE).to_s)
    DanbooruLogger.info("Content-Security-Policy violation: #{report.to_json}")

    head 204
  rescue JSON::ParserError
    head 400
  end
end
