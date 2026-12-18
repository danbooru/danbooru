# frozen_string_literal: true

# The error page for exceptions that `ApplicationController#rescue_exception` doesn't handle. These are errors raised by
# middleware, by Rails before or after the controller action (like malformed params), or by `rescue_exception` itself.
#
# ActionDispatch::ShowExceptions calls it with the status in the path, e.g. `/400`.
#
# It doesn't use the database, the session, the layout, the params, or the Accept header, since any of them may be what
# failed. It takes the format from the URL's file extension instead.
#
# @see config/initializers/exceptions.rb
class ExceptionsApp
  # @rbs env: Hash[untyped, untyped] -- The Rack environment
  # @rbs return: Array[untyped] -- The Rack response
  def self.call(env)
    request = ActionDispatch::Request.new(env)
    exception = request.get_header("action_dispatch.exception")
    status = request.path_info.delete_prefix("/").to_i
    expected = status < 500

    DanbooruLogger.log(exception, expected: expected)
    ApplicationMetrics[:rails_exceptions_total][exception: exception.class.name, controller: "", action: "", expected: expected.to_s].increment

    case exception.class.name
    when "ActionController::BadRequest", "ActionDispatch::Http::MimeNegotiation::InvalidType"
      # The message may contain raw bytes from the request, in a string marked as binary.
      message = exception.message.dup.force_encoding("UTF-8").scrub.truncate(500)
      message = "Invalid request parameters: the multipart form data is empty or incomplete" if exception.cause.is_a?(Rack::Multipart::EmptyContentError)
    when "ActionController::UnknownHttpMethod"
      message = "The HTTP method isn't supported"
    when "ActionDispatch::RemoteIp::IpSpoofAttackError"
      message = "The Client-IP, Forwarded, and X-Forwarded-For headers don't match"
    when "Puma::ThreadPool::ForceShutdown"
      message = "The server is restarting. Try again later"
    when "Rack::Timeout::RequestTimeoutError"
      message = "Your request took too long to complete and was canceled"
    else
      message = expected ? Rack::Utils::HTTP_STATUS_CODES[status] : "An unexpected error has occurred"
    end

    backtrace = expected ? [] : Rails.backtrace_cleaner.clean(exception.backtrace.to_a)
    api_response = { success: false, error: exception.class.name, message: message, backtrace: backtrace }

    path = request.get_header("action_dispatch.original_path")

    if path.end_with?(".json")
      content_type = "application/json"
      body = api_response.to_json
    elsif path.end_with?(".xml")
      content_type = "application/xml"
      body = api_response.to_xml(root: "result")
    else
      content_type = "text/html"
      body = html_page(status, message, exception, backtrace)
    end

    headers = {
      **ActionDispatch::Response.default_headers,
      "content-type" => "#{content_type}; charset=utf-8",
      "cache-control" => "no-store",
      "content-security-policy" => "default-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
    }
    headers["allow"] = "GET, HEAD, POST, PUT, PATCH, DELETE" if status == 405

    [status, headers, [body]]
  end

  private_class_method def self.html_page(status, message, exception, backtrace)
    title = "#{status} #{Rack::Utils::HTTP_STATUS_CODES[status]}"
    details = "<p>Details: #{ERB::Util.h(exception.class.name)} exception raised.</p><pre>#{ERB::Util.h(backtrace.join("\n"))}</pre>" if backtrace.present?

    <<~HTML
      <!doctype html>
      <html lang="en"><head><meta charset="utf-8"><title>#{ERB::Util.h(title)}</title></head>
      <body><h1>#{ERB::Util.h(title)}</h1><p>#{ERB::Util.h(message)}</p>#{details}</body></html>
    HTML
  end
end
