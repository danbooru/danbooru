# Show a minimal error page for exceptions that `ApplicationController#rescue_exception` doesn't handle.
#
# Move ShowExceptions to the top of the middleware stack, so it handles errors raised by other middleware too. Only
# errors raised by Puma itself, like malformed HTTP requests, reach `lowlevel_error_handler` in config/puma.rb.
#
# When RAILS_ENV is development, errors are swallowed by the BetterErrors gem instead.
Rails.application.config.middleware.move_before 0, ActionDispatch::ShowExceptions
Rails.application.config.exceptions_app = ->(env) { ExceptionsApp.call(env) }

# Set the status for errors that Rails returns a 500 for by default. This doesn't use
# `config.action_dispatch.rescue_responses`, because Rails has already read it by the time initializers run.
ActionDispatch::ExceptionWrapper.rescue_responses.merge!(
  "ActionDispatch::RemoteIp::IpSpoofAttackError" => :bad_request,
  "Puma::ThreadPool::ForceShutdown" => :service_unavailable,
)
