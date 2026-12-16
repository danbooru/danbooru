# This file runs after config/boot.rb and before config/environment.rb. It loads
# Rails, loads the gems, loads the Danbooru configuration, and does some basic
# Rails configuration.
#
# @see https://guides.rubyonrails.org/initialization.html

require_relative "boot"

require "rails"
# Pick the frameworks you want:
require "active_model/railtie"
require "active_job/railtie"
require "active_record/railtie"
# require "active_storage/engine"
require "action_controller/railtie"
require "action_mailer/railtie"
# require "action_mailbox/engine"
# require "action_text/engine"
require "action_view/railtie"
# require "action_cable/engine"
require "rails/test_unit/railtie"

require "dotenv"

# Patch Dotenv to log at debug level so that "[dotenv] Loaded .env" messages aren't seen on startup.
def (Dotenv::Rails.logger).add(_level, ...) = super(Logger::DEBUG, ...)
Dotenv::Rails.load

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

# Only load BetterErrors when running the server, since it takes ~200ms to load.
require "better_errors" if Rails.env.development? && defined?(Rails::Server)

# Load the default Danbooru configuration from config/danbooru_default_config.rb
# and the custom config from config/danbooru_local_config.rb.
begin
  require_relative "danbooru_default_config"
  require_relative ENV.fetch("DANBOORU_CONFIG_FILE", "danbooru_local_config")
rescue LoadError
end

require_relative "../app/logical/danbooru/url"

module Danbooru
  mattr_accessor :config

  # if danbooru_local_config exists then use it as the config, otherwise use danbooru_default_config.
  if defined?(CustomConfiguration)
    self.config = EnvironmentConfiguration.new(CustomConfiguration.new)
  else
    self.config = EnvironmentConfiguration.new(Configuration.new)
  end

  class Application < Rails::Application
    # Use the responders controller from the responders gem
    config.app_generators.scaffold_controller :responders_controller

    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0
    config.active_record.schema_format = :sql

    # Leave out comments on extensions, since only the extension's owner can set them when loading the schema. This also
    # leaves out comments on tables and columns.
    ActiveRecord::Tasks::DatabaseTasks.structure_dump_flags = ["--no-comments"]

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks dtext_rb])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    config.autoload_paths += %W[#{config.root}/app/presenters #{config.root}/app/logical/concerns #{config.root}/app/logical #{config.root}/app/mailers]
    config.time_zone = "Eastern Time (US & Canada)"
    config.active_model.i18n_customize_full_message = true

    # Hide sensitive model attributes and request params in exception messages
    # and logs. Symbols are substring matches, so they match any attribute or
    # request param containing the word 'password' etc.
    #
    # https://guides.rubyonrails.org/configuring.html#config-filter-parameters
    if !Rails.env.local?
      config.filter_parameters += [
        :password,               # Login and password change params, and users.bcrypt_password_hash.
        :api_key,                # The `api_key` param used for API authentication.
        :secret,                 # The signed 2FA secret used during 2FA setup, and users.totp_secret.
        :token,                  # The CSRF authenticity token.
        :code,                   # 2FA codes, backup codes, and upgrade codes.
        :credential,             # Site credentials (cookies, tokens, and passwords for source sites).
        :ip_addr,                # IP addresses in params and columns (users.last_ip_addr, user_events.ip_addr, etc).
        :address,                # Email addresses in params and columns (email_addresses.address, etc).
        "dmca.name",             # Personal info in DMCA submission params.
        "dmca.email",            # Personal info in DMCA submission params.
        "dmca.proof",            # Personal info in DMCA submission params.
        "dmca.signature",        # Personal info in DMCA submission params.
        "search.email",          # Email addresses in DMCA search params.
        :email_verification_key, # The token in email verification links.
        :signed_id,              # The token in password reset links.
        :signed_login_event,     # The token in login verification links.
      ]
    end

    # Trust the same proxies as Rails' default list, but parse each IP once instead of once per trusted IP range.
    config.action_dispatch.trusted_proxies = [lambda do |ip|
      addr = IPAddr.new(ip) if ip.is_a?(String)
      !addr.nil? && ActionDispatch::RemoteIp::TRUSTED_PROXIES.any? { |proxy| proxy.include?(addr) }
    end]

    raise "Danbooru.config.secret_key_base not configured" if Danbooru.config.secret_key_base.blank?
    config.secret_key_base = Danbooru.config.secret_key_base

    # https://guides.rubyonrails.org/active_record_encryption.html
    config.active_record.encryption.primary_key = Danbooru.config.active_record_encryption_primary_key
    config.active_record.encryption.deterministic_key = Danbooru.config.active_record_encryption_deterministic_key
    config.active_record.encryption.key_derivation_salt = Danbooru.config.active_record_encryption_key_derivation_salt

    # https://guides.rubyonrails.org/action_mailer_basics.html#intercepting-and-observing-emails
    # app/logical/email_delivery_logger.rb
    config.action_mailer.interceptors = ["EmailDeliveryLogger"]

    # https://guides.rubyonrails.org/configuring.html#config-action-mailer-delivery-job
    # app/jobs/mail_delivery_job.rb
    config.action_mailer.delivery_job = "MailDeliveryJob"

    logger           = ActiveSupport::Logger.new($stderr)
    config.logger    = ActiveSupport::TaggedLogging.new(logger)
    config.log_tags  = [->(_req) { "PID:#{Process.pid}" }]
    config.log_level = Danbooru.config.log_level

    config.action_controller.action_on_unpermitted_parameters = :raise

    # https://guides.rubyonrails.org/configuring.html#config-active-record-async-query-executor
    config.active_record.async_query_executor = :global_thread_pool
    config.active_record.global_executor_concurrency = Danbooru.config.max_concurrency.to_i

    if ENV["DOCKER_IMAGE_REVISION"].present?
      config.x.git_hash = ENV["DOCKER_IMAGE_REVISION"]
    elsif system("type git > /dev/null && git rev-parse --show-toplevel > /dev/null")
      config.x.git_hash = `git rev-parse HEAD`.strip
    else
      config.x.git_hash = nil
    end

    config.x.git_date = begin
      if ENV["DOCKER_IMAGE_COMMIT_DATE"].present?
        Time.iso8601(ENV["DOCKER_IMAGE_COMMIT_DATE"]).utc
      elsif system("type git > /dev/null && git rev-parse --show-toplevel > /dev/null")
        Time.at(Integer(`git show --no-patch --format=%ct HEAD`, 10)).utc
      end
    rescue ArgumentError
      nil
    end

    # In development mode, allow the site to be embedded in an <iframe> so that it can be viewed inside things like VS Code or Github Codespaces.
    config.action_dispatch.default_headers.delete("X-Frame-Options") if Rails.env.local?

    # Don't let other sites keep a reference to windows they open Danbooru in.
    config.action_dispatch.default_headers["Cross-Origin-Opener-Policy"] = "same-origin"

    # Turn off browser features the site doesn't use. Rails' `permissions_policy` config isn't used because it sends the old
    # Feature-Policy header. Don't add `fullscreen=(self)` or `autoplay=(self)`; it would block them in the Flash player's iframe.
    config.action_dispatch.default_headers["Permissions-Policy"] = %w[
      accelerometer bluetooth camera display-capture geolocation gyroscope hid magnetometer microphone midi payment serial usb
    ].map { |feature| "#{feature}=()" }.join(", ")

    # Disable the origin check to fix `HTTP Origin header didn't match request.base_url` errors when running behind a reverse
    # proxy. This is necessary because some reverse proxies (such as Github Codespaces) set the Origin header incorrectly.
    if ENV["DANBOORU_REVERSE_PROXY"] == "true"
      config.action_controller.forgery_protection_origin_check = false
    end

    canonical_url = Danbooru::URL.parse!(Danbooru.config.canonical_url)
    config.relative_url_root = canonical_url.path.presence

    # The host for links generated outside of a request, in emails and by `Routes`. Don't set `default_url_options` on the
    # routes instead, because then Rails uses a slower way of generating every link on the site.
    config.action_mailer.default_url_options = {
      host: canonical_url.host,
      port: canonical_url.port,
    }
  end

  I18n.enforce_available_locales = false
  Regexp.timeout = 0.1
end
