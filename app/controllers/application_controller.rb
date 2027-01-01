# frozen_string_literal: true

class ApplicationController < ActionController::Base
  class PageRemovedError < StandardError; end
  class RequestBodyNotAllowedError < StandardError; end
  class ParamTooLongError < StandardError; end
  class TwoFactorRequiredError < StandardError; end

  # Max length of a GET parameter value.
  MAX_GET_PARAMETER_LENGTH = 16.kilobytes

  # How long authentication for sensitive actions lasts
  AUTHENTICATION_TIMEOUT = 15.minutes

  include Pundit::Authorization

  helper_method :search_params, :permitted_attributes, :show_votes?, :preview_size

  self.responder = ApplicationResponder

  # The actions that use `requires_reauthentication`, or :all for every action.
  class_attribute :reauthenticated_actions, instance_accessor: false, default: Set.new.freeze

  # Make the user reenter their password before these actions. This needs a login session, so API keys can't use them.
  #
  # @rbs only: (Array[Symbol] | Symbol)? -- The actions to protect, or nil for every action.
  def self.requires_reauthentication(only: nil)
    if only.nil? || reauthenticated_actions == :all
      self.reauthenticated_actions = :all
    else
      self.reauthenticated_actions = (reauthenticated_actions | Array(only).map(&:to_s)).freeze
    end

    before_action :requires_reauthentication, only: only
  end

  #: ((String | Symbol) action) -> bool
  def self.requires_reauthentication?(action)
    reauthenticated_actions == :all || action.to_s.in?(reauthenticated_actions)
  end

  skip_forgery_protection if: -> { SessionLoader.new(request).has_api_authentication? }
  before_action :check_get_body
  before_action :check_oversized_get_params
  before_action :check_pagination_params
  before_action :check_model_params
  before_action :check_null_bytes
  before_action :reset_current_user
  before_action :delete_host_only_session_cookie
  before_action :set_current_user
  before_action :normalize_search
  before_action :ip_ban_check
  before_action :set_variant
  before_action :add_headers
  before_action :require_2fa
  before_action :redirect_if_name_invalid?
  after_action :verify_authorized, if: -> { Rails.env.local? }
  after_action :skip_session_if_publicly_cached
  after_action :delete_stale_beta_feature_cookies
  after_action :reset_current_user
  layout "default"

  rescue_from Exception, with: :rescue_exception

  def self.rescue_with(*klasses, status: 500)
    rescue_from(*klasses) do |exception|
      render_error_page(status, exception)
    end
  end

  # Mark an action as for anonymous users only. The current user won't be loaded, instead the user will be set to the
  # anonymous user. The session cookie won't be sent back, so the response can't overwrite a newer login cookie.
  #
  # The user is set before any other callbacks run, so that error pages raised by earlier callbacks have a current user.
  def self.anonymous_only(*_actions, **options)
    skip_before_action :reset_current_user, **options
    skip_before_action :set_current_user, **options
    skip_before_action :redirect_if_name_invalid?, **options
    prepend_before_action(**options) do
      reset_current_user
      CurrentUser.user = User.anonymous
      request.session_options[:skip] = true
    end
  end

  def self.verify_captcha(**options)
    before_action -> { CaptchaService.new.verify_request!(request) }, **options
  end

  private

  # Truncate the flash messages saved for the next request, so a long message can't overflow the 4KB session cookie.
  # This runs after the action, its callbacks, and any `rescue_from` handler, but before the flash is saved.
  def process_action(...)
    super
  ensure
    request.flash_hash&.to_session_value&.dig("flashes")&.each do |key, value|
      next unless value.is_a?(String)

      truncated = value.truncate_bytes(500, omission: "...")
      # Characters like `<` take 6 bytes each in the session's JSON, so shorten the message until it fits.
      truncated = truncated.truncate_bytes(truncated.bytesize / 2, omission: "...") while truncated.to_json.bytesize > 1000
      flash[key] = truncated if truncated != value
    end
  end

  # Responds to a request and returns either an HTML, JS, JSON, or XML response, depending on the requested response format.
  #
  # If the model has errors, an error notice will be shown for HTML or JS responses.
  #
  # @rbs subject: untyped -- The model, collection, or other object to return in response.
  # @rbs notice: String? -- An optional notice message to display for HTML or JS responses. The notice should be in
  #   DText.
  #
  # @see https://github.com/heartcombo/responders
  def respond_with(subject, *args, notice: nil, **options, &block)
    if params[:redirect].to_s.present? && params[:action] == "index" && action_methods.include?("show")
      redirect_to_show(subject) and return
    end

    # Preload the associations included with `only=` and hide the included records the user can't see.
    if params[:only].present? && (request.format.json? || request.format.xml?)
      records = subject.is_a?(ActiveRecord::Relation) ? subject.load.to_a : Array.wrap(subject)

      if records.present? && records.all?(ApplicationRecord)
        includes = records.group_by(&:class).map do |model, model_records|
          associations = ParameterBuilder.new(params[:only], model).includes_parameters
          ActiveRecord::Associations::Preloader.new(records: model_records, associations: associations).call
          [model_records, associations]
        end

        # Serializing included records is slow, so limit how many can be included to prevent DoS with huge responses.
        if includes.sum { |model_records, associations| ApplicationRecord.included_records(model_records, associations).size } > ParameterBuilder::MAX_INCLUDED_RECORDS
          raise ParameterBuilder::Error, "Too many included records (max: #{ParameterBuilder::MAX_INCLUDED_RECORDS}). Use a lower limit or fewer includes."
        end

        includes.each do |model_records, associations|
          ApplicationRecord.hide_invisible_includes!(model_records, associations, current_user)
        end
      end
    end

    if subject.respond_to?(:errors) && subject.errors.present?
      notice = subject.errors.full_messages.first
    end

    if notice.present? && (request.format.html? || request.format.js?)
      if request.format.html? && !request.get? && !request.head?
        flash[:notice] = notice.truncate_bytes(500, omission: "...")
      elsif request.format.js?
        flash.now[:notice] = DText.new(notice.truncate_bytes(500, omission: "..."), inline: true).format_text
      else
        flash.now[:notice] = notice.truncate_bytes(500, omission: "...")
      end
    end

    @current_item = subject

    super

    # If the action rendered a page instead of redirecting (e.g. a form that failed validation), show the notice on this
    # page only, not again on the next page.
    flash.discard(:notice) if request.format.html? && !request.get? && !request.head? && !response.redirect?
  end

  # Used to redirect a search directly to the result page when a search returns only one result.
  # Example: /wiki_pages?search[title]=touhou&redirect=true.
  def redirect_to_show(items)
    if params[:redirect].to_s.truthy? && items.one? && item_matches_params(items.first)
      format = request.format.symbol unless request.format.html?
      redirect_to send("#{controller_path.singularize}_path", items.first, variant: params[:variant], format: format)
      true
    else
      false
    end
  end

  def item_matches_params(*)
    true
  end

  protected

  def add_headers
    response.headers["Access-Control-Allow-Origin"] = "*"
    response.headers["X-Git-Hash"] = Rails.application.config.x.git_hash
  end

  concerning :ExceptionHandlingMethods do
    private

    def rescue_exception(exception)
      case exception
      when ActionView::Template::Error
        rescue_exception(exception.cause)
      when ActiveRecord::QueryCanceled
        render_error_page(500, exception, template: "static/search_timeout", message: "The database timed out running your query.")
      when ActionDispatch::Http::Parameters::ParseError
        # Discard the body and the format guessed without it, otherwise rendering the error page raises
        # the same error again.
        request.request_parameters = ActiveSupport::HashWithIndifferentAccess.new
        request.delete_header("action_dispatch.request.formats")
        render_error_page(400, exception, message: exception.message)
      when ActionController::BadRequest, ActionController::ParameterMissing, ActionController::UnfilteredParameters
        render_error_page(400, exception, message: exception.message)
      when ActionDispatch::RemoteIp::IpSpoofAttackError
        render_error_page(400, exception, message: "The Client-IP, Forwarded, and X-Forwarded-For headers don't match")
      when RequestBodyNotAllowedError
        render_error_page(400, exception, message: "Request body not allowed for #{request.method} request")
      when SessionLoader::AuthenticationFailure, CaptchaService::Error
        render_error_page(401, exception, message: exception.message)
      when TwoFactorRequiredError, ActionController::InvalidAuthenticityToken, ActionController::UnpermittedParameters, ActionController::Redirecting::UnsafeRedirectError
        render_error_page(403, exception, message: exception.message)
      when ActionController::InvalidCrossOriginRequest
        # Raised after rendering when another site loads a .js page in a <script> tag. Don't send the error page as Javascript either.
        render_error_page(403, exception, message: exception.message, format: :html)
      when ActiveSupport::MessageVerifier::InvalidSignature, # raised by `find_signed!`
          User::PrivilegeError,
          Pundit::NotAuthorizedError
        render_error_page(403, exception, template: "static/access_denied", message: "Access denied")
      when ActiveRecord::RecordNotFound
        render_error_page(404, exception, message: "That record was not found.")
      when ActionController::RoutingError
        render_error_page(405, exception, message: exception.message)
      when ActionController::UnknownFormat, ActionView::MissingTemplate
        render_error_page(406, exception, message: "#{request.format} is not a supported format for this page")
      when PaginationExtension::PaginationError
        render_error_page(410, exception, template: "static/pagination_error", message: exception.message)
      when PostQuery::TagLimitError
        render_error_page(422, exception, template: "static/tag_limit_error", message: "You cannot search for more than #{current_user.tag_query_limit} tags at a time.")
      when IqdbClient::UnavailableError
        render_error_page(503, exception, message: exception.message)
      when IqdbClient::Error, ParamTooLongError, Date::Error, Searchable::SearchError, Aggregatable::Error, DText::Error, PostQuery::Error, PostVersion::SearchError, ParameterBuilder::Error, ArrayAttribute::InvalidValueError, UpgradeCode::InvalidCodeError, UpgradeCode::RedeemedCodeError, UpgradeCode::AlreadyUpgradedError
        render_error_page(422, exception, message: exception.message)
      when ActiveRecord::RecordNotUnique
        # Raised when two requests create the same record at once, and both pass the uniqueness validation before
        # either is saved. Don't show the exception message, because it includes the duplicated values.
        render_error_page(422, exception, message: "That record already exists.")
      when ->(e) { e.is_a?(ActiveRecord::StatementInvalid) && e.cause.is_a?(PG::InvalidRegularExpression) }
        render_error_page(422, exception, message: exception.cause.message.squish.delete_prefix("ERROR: ").upcase_first)
      when ActiveModel::RangeError
        # Raised when a number that wasn't caught by a validation doesn't fit in the database column.
        render_error_page(422, exception, message: "Number is out of range.")
      when RateLimiter::RateLimitError
        render_error_page(429, exception, message: "You're doing that too fast. Wait a minute and try again.")
      when PageRemovedError
        render_error_page(451, exception, template: "static/page_removed_error", message: "This page has been removed because of a takedown request")
      when Rack::Timeout::RequestTimeoutException
        render_error_page(500, exception, message: "Your request took too long to complete and was canceled.")
      when NotImplementedError
        render_error_page(501, exception, message: "This feature isn't available: #{exception.message}")
      when ActiveRecord::ConnectionNotEstablished, PG::ConnectionBad
        render_error_page(503, exception, message: "The database is unavailable. Try again later.", layout: "blank")
      else
        raise exception if Rails.env.development? || Danbooru.config.debug_mode.to_s.truthy?
        render_error_page(500, exception)
      end
    end

    def render_error_page(status, exception = nil, message: "", template: "static/error", format: request.format.symbol, layout: "default")
      @exception = exception
      @expected = status < 500
      @message = message.to_s.encode("utf-8", invalid: :replace, undef: :replace)
      @backtrace = Rails.backtrace_cleaner.clean(@exception.backtrace) if @exception
      format = :html unless format.in?(%i[html json xml js atom])

      @api_response = { success: false, error: @exception.class.to_s, message: @message, backtrace: @backtrace }

      # if InvalidAuthenticityToken was raised, CurrentUser isn't set so we have to use the blank layout.
      layout = "blank" if CurrentUser.user.nil?

      if @exception
        DanbooruLogger.log(@exception, expected: @expected)

        ApplicationMetrics[:rails_exceptions_total][
          exception: @exception.class.name,
          controller: controller_name,
          action: action_name,
          expected: @expected.to_s,
        ].increment
      end

      # Discard the response if the exception was raised after rendering, e.g. by an after_action.
      if performed?
        self.response_body = nil
        @_response_body = nil
        response.delete_header("Content-Type")
      end

      # Don't cache errors, even if the action called `expires_in` before raising the error.
      response.cache_control.clear

      render template, layout: layout, status: status, formats: format
    rescue ActionView::MissingTemplate
      render "static/error", layout: layout, status: status, formats: format
    end
  end

  concerning :AuthenticationMethods do
    private

    def set_current_user
      CurrentUser.request = request
      SessionLoader.new(request).load
    end

    def reset_current_user
      CurrentUser.user = nil
      CurrentUser.safe_mode = false
      CurrentUser.request = nil
    end

    def require_2fa
      return if !current_user.requires_2fa? || current_user.has_2fa?

      raise TwoFactorRequiredError, "You must enable two-factor authentication to use your account" if !request.format.html?

      redirect_to main_app.edit_user_totp_path(current_user)
    end

    def requires_reauthentication
      return if current_user.is_anonymous?

      last_authenticated_at = session[:last_authenticated_at]
      if session[:user_id] != current_user.id || last_authenticated_at.blank? || Time.zone.parse(last_authenticated_at) < AUTHENTICATION_TIMEOUT.ago
        redirect_to main_app.confirm_password_session_path(url: request.fullpath)
      end
    end
  end

  concerning :AuthorizationMethods do
    private

    # Checks whether the current user is authorized to perform the current action. Also checks the rate limit for the action.
    #
    # @rbs record: untyped -- The record, relation, or model class to authorize.
    # @rbs action: (String | Symbol)? -- The name of the action to authorize. Defaults to the controller action name.
    # @rbs policy_class: Class? -- The policy class to use. If nil, the policy class will be determined by the record.
    # @rbs return: untyped -- The authorized record.
    # @raise [Pundit::NotAuthorizedError] If the user is not authorized to perform the action.
    # @see https://github.com/varvet/pundit
    def authorize(record, action = nil, policy_class: nil)
      super
      check_rate_limit(record, policy_class: policy_class)
      record
    end

    # Checks the rate limit for the current controller action. Looks up the corresponding policy class and calls
    # `rate_limit_for_<action>` if it exists, or `rate_limit_for_read` or `rate_limit_for_write` if not.
    #
    # @raise [RateLimiter::RateLimitError] If the rate limit is exceeded.
    def check_rate_limit(record, policy_class: nil)
      policy = find_policy(record, policy_class: policy_class)
      rate_limit = policy.rate_limit(action_name, request)
      return if rate_limit.blank?

      key = "#{controller_name}:#{action_name}"
      rate_limiter = RateLimiter.build(action: key, **rate_limit.to_h, user: current_user, request: request)

      headers["X-Rate-Limit"] = rate_limiter.to_json
      rate_limiter.limit!
    end

    def find_policy(record, policy_class: nil)
      if policy_class
        policy_class.new(pundit_user, record)
      else
        pundit.policy!(record)
      end
    end
  end

  # If the session cookie domain is set (e.g. `.donmai.us`), delete any old session cookie set for the current host only
  # (e.g. `danbooru.donmai.us`). Otherwise the browser sends both cookies and we may read the stale one.
  def delete_host_only_session_cookie
    name = Danbooru.config.session_cookie_name
    session_cookies = request.get_header("HTTP_COOKIE").to_s.split(";").count { it.strip.start_with?("#{name}=") }

    if Danbooru.config.session_cookie_domain.present? && session_cookies > 1
      response.delete_cookie(name, path: request.session_options[:path] || "/")
    end
  end

  # Render publicly cached responses in the default time zone. Otherwise their timestamps would use the time zone of
  # whichever user happened to load the page first.
  def expires_in(seconds, options = {})
    Time.zone = Time.zone_default if options[:public]
    super
  end

  # Skip setting the session cookie if the response is being publicly cached to
  # prevent the user's session cookie from being leaked to other users. Also drop
  # the rate limit header, which contains the user's ID, IP subnet, and session ID.
  def skip_session_if_publicly_cached
    if response.cache_control[:public] == true
      request.session_options[:skip] = true
      response.headers.delete("X-Rate-Limit")
    end
  end

  # Don't delete cookies in publicly cached responses, because the Set-Cookie header would be sent to other users.
  def delete_stale_beta_feature_cookies
    BetaFeature.delete_stale_cookies(cookies) unless response.cache_control[:public] == true
  end

  def set_variant
    request.variant = params[:variant].try(:to_sym)

    # Fix `request.format.html?` returning false when the request is made with `Accept: */*` or `Accept: */*,image/webp`
    request.format = :html if request.formats.include?(Mime::ALL) && (request.format == Mime::ALL || request.format.to_s.start_with?("image/"))
  end

  # Reject GET requests with a request body. Sometimes users write scripts that accidentally send the params in the body
  # instead of the URL, which is against spec.
  def check_get_body
    if request.body&.size.to_i > 0 && (request.get? || request.head? || request.options?) && request.method == request.request_method
      raise RequestBodyNotAllowedError
    end
  end

  # Reject GET parameter values that are too long. Normally GET parameters limited by the overall URL length, but
  # it's possible to use POST with `X-HTTP-Method-Override: GET` to send oversized parameters in the request body.
  def check_oversized_get_params
    return unless request.get? || request.head?

    params.except(:controller, :action, :format).each do |name, value|
      check_param_length!(name.to_s, value)
    end
  end

  def check_param_length!(name, value)
    case value
    when String
      raise ParamTooLongError, "#{name} parameter is too long (max: #{MAX_GET_PARAMETER_LENGTH} bytes)" if value.bytesize > MAX_GET_PARAMETER_LENGTH
    when ActionController::Parameters
      value.each_value { |item| check_param_length!(name, item) }
    when Array
      value.each { |item| check_param_length!(name, item) }
    end
  end

  # Reject `page` and `limit` params that aren't strings or integers, like `limit[]=1` or `{"limit": true}` in a JSON body.
  def check_pagination_params
    params.slice(:page, :limit).each do |name, value|
      raise ActionController::BadRequest, "#{name} parameter must be a string or an integer" unless value.nil? || value.is_a?(String) || value.is_a?(Integer)
    end
  end

  # Reject parameters containing null bytes. PostgreSQL doesn't allow null bytes in strings, so otherwise they cause
  # errors in any search or form that uses the parameter.
  def check_null_bytes
    raise ActionController::BadRequest, "Parameters can't contain null bytes" if contains_null_byte?(params.to_unsafe_h)
  end

  def contains_null_byte?(value)
    case value
    when String
      value.include?("\0")
    when Hash
      value.any? { |name, item| contains_null_byte?(name.to_s) || contains_null_byte?(item) }
    when Array
      value.any? { |item| contains_null_byte?(item) }
    else
      false
    end
  end

  def redirect_if_name_invalid?
    if request.format.html? && !current_user.is_anonymous? && current_user.name_invalid?
      flash[:notice] = "You must change your username to continue using #{Danbooru.config.app_name}"
      redirect_to change_name_user_path(current_user)
    end
  end

  def ip_ban_check
    raise User::PrivilegeError if !request.get? && !request.head? && !current_user.is_moderator? && IpBan.hit!(:full, request.remote_ip)
  end

  # The user making the request, or the anonymous user if they aren't logged in. Typed as never nil, but don't call it in
  # callbacks that run before `set_current_user`.
  def current_user #: User
    CurrentUser.user #: User
  end

  def pundit_user
    current_user
  end

  # Reject requests where the model's params aren't a hash (e.g. `POST /comments?comment=foo`). Most controllers expect
  # `params[:comment]` to be a hash and raise an error otherwise.
  def check_model_params
    key = controller_name.singularize
    raise ActionController::BadRequest, "#{key} parameter must be a hash" if params.key?(key) && !params[key].is_a?(ActionController::Parameters)
  end

  # Used by Pundit's `permitted_attributes`. Reject model params that aren't a hash (e.g. `comment=foo` or `comment[]=foo`),
  # which would otherwise raise an error when they're permitted.
  def pundit_params_for(record)
    key = Pundit::PolicyFinder.new(record).param_key
    model_params = params.fetch(key, {})
    raise ActionController::BadRequest, "#{key} parameter must be a hash" unless model_params.is_a?(ActionController::Parameters)

    model_params
  end

  # Return the URL if it's a local path, or nil otherwise. `url_from` isn't enough because it allows `javascript://<host>/...`.
  # Control characters are rejected because browsers ignore tabs and newlines in URLs, so `/<tab>/host` means `//host`.
  def local_path(url)
    url.to_s if url.to_s.match?(%r{\A/(?![/\\])[^[:cntrl:]]*\z})
  end

  # Remove blank `search` params from the url.
  #
  # /tags?search[name]=touhou&search[category]=&search[order]=
  # => /tags?search[name]=touhou
  def normalize_search
    params[:search] = ActionController::Parameters.new unless params[:search].is_a?(ActionController::Parameters)
    return unless request.get? || request.head?

    deep_reject_blank = lambda do |hash|
      hash.reject { |_k, v| (v.blank? && v != false) || (v.is_a?(Hash) && deep_reject_blank.call(v).blank?) }
    end
    nonblank_search_params = deep_reject_blank.call(params[:search])

    if nonblank_search_params != params[:search]
      params[:search] = nonblank_search_params
      redirect_to url_for(params: params.except(:controller, :action, :index).permit!)
    end
  end

  def search_params
    params.fetch(:search, {}).permit!
  end

  # Get a single search param, for actions that use one to look up a record (e.g. `search[post_id]=1`).
  #
  # @rbs name: Symbol -- The name of the search param.
  # @rbs return: String? -- The value of the param, or nil if it's missing or blank.
  # @raise [Searchable::SearchError] If the param is an array or a hash, which returns a 422 error.
  def search_param(name)
    ApplicationRecord.parse_search_params!(search_params, name => :string)[name]
  end

  # Whether to show the score and vote buttons under post thumbnails. Taken from the `show_votes` URL param if
  # present, otherwise from the `post_preview_show_votes` cookie set by the "Show scores" option.
  #
  # @rbs return: bool -- True if votes should be shown, false by default.
  def show_votes?
    show_votes = params[:show_votes] if params[:show_votes].is_a?(String)
    (show_votes.presence || cookies[:post_preview_show_votes].presence || "false").truthy?
  end

  # The size of post and media asset thumbnails. Taken from the `size` URL param if present, otherwise from the
  # `post_preview_size` cookie set by the thumbnail size menu.
  #
  # @rbs return: String -- The thumbnail size. Defaults to `PostGalleryComponent::DEFAULT_SIZE`.
  def preview_size
    size = params[:size] if params[:size].is_a?(String)
    size.presence || cookies[:post_preview_size].presence || PostGalleryComponent::DEFAULT_SIZE
  end

  # The number of items per page. Taken from the `limit` URL param if present, otherwise from the user's "Posts per
  # page" setting.
  #
  # @rbs return: String | Integer -- The number of items per page. The paginator clamps it to its maximum.
  def per_page
    params[:limit].presence || current_user.per_page
  end
end
