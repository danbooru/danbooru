# frozen_string_literal: true

module ApplicationHelper
  USER_DATA_ATTRIBUTES = %i[
    id name level level_string theme comment_threshold default_image_size time_zone per_page
  ] + User::ACTIVE_BOOLEAN_ATTRIBUTES + User::Roles.map { |role| :"is_#{role}?" }

  COOKIE_DATA_ATTRIBUTES = %i[
    news-ticker hide_upgrade_account_notice hide_verify_account_notice
    hide_dmail_notice show-relationship-previews post_preview_size
    post_preview_show_votes
  ]

  # The hint for submitting a form with Ctrl+Enter, or Cmd+Return on macOS.
  def submit_shortcut_hint #: String
    tag.span("Ctrl+Enter to submit", class: "desktop-only", data: { mac_text: "⌘Return to submit" })
  end

  # Use the revert listing when searching for the versions of a single record (e.g. `search[post_id]=1234`), or the
  # standard listing otherwise (e.g. `search[post_id]=1,2,3`).
  def listing_type(*fields, member_check: true, types: [:revert, :standard])
    single_record = fields.any? { |field| params.dig(:search, field).to_s.match?(/\A\d+\z/) }
    (single_record && (!member_check || CurrentUser.is_member?)) ? types[0] : types[1]
  end

  def diff_list_html(this_list, other_list, ul_class: ["diff-list"], li_class: [], show_unchanged: true)
    diff = SetDiff.new(this_list, other_list)
    render "diff_list", diff: diff, ul_class: ul_class, li_class: li_class, show_unchanged: show_unchanged
  end

  def diff_name_html(this_name, other_name)
    DiffBuilder.new(this_name, other_name, /./).build
  end

  def diff_body_html(record, other, field)
    if other.blank?
      return h(record[field]).gsub(/\r?\n/, '<span class="paragraph-mark">¶</span><br>').html_safe
    end

    # Split text into HTML tags, words, spaces, newlines, and single characters. Example:
    # "Hello <b>world</b>,  a < b\r\n!" => ["Hello", " ", "<b>", "world", "</b>", ",", "  ", "a", " ", "<", " ", "b", "\r\n", "!"]
    pattern = /(?:<[^<>\n]+>)|(?:\w+)|(?:[ \t]+)|(?:\r?\n)|(?:.+?)/
    DiffBuilder.new(record[field], other[field], pattern).build
  end

  def status_diff_html(record)
    return "New" if record.previous.blank?

    statuses = record.class.status_fields.filter_map do |field, status|
      changed = record.has_attribute?(field) ? record[field] != record.previous[field] : record.send(field)
      status if changed
    end

    tag.div(class: "version-statuses") do
      safe_join(statuses, tag.br)
    end
  end

  # The path of the current page, with the same params except for the given changes.
  #
  # Pass request params to `url_for` in `params:`, so that params like `host` aren't treated as URL options.
  #
  # @rbs **params: untyped -- The params to add or change. Params that are nil are removed.
  # @rbs return: String -- The path, with the params as the query string.
  def current_page_path(**params)
    route = request.path_parameters
    # Only include params from the request body if it's a POST overridden to be a GET.
    request_params = (request.get? || request.head?) ? request.params : request.query_parameters
    url_for(**route, params: request_params.except(*route.keys).merge(params))
  end

  # The path of the current page with only the given params.
  #
  # @rbs **params: untyped -- The params to keep. Values that are blank, aren't strings, or are over 300 characters are
  #   left out.
  # @rbs return: String -- The path, with the params as the query string.
  def current_path_with(**params)
    query = params.select { |_name, value| value.is_a?(String) && value.present? && value.length <= 300 }.to_query
    query.present? ? "#{request.path}?#{query}" : request.path
  end

  # The current `page` param, if it's a valid page like `2`, `a1234`, or `b1234`.
  def current_page_param #: String?
    page = request.query_parameters["page"]
    page if page.is_a?(String) && page.match?(/\A[ab]?\d{1,10}\z/)
  end

  def subnav_link_to(*args, **options, &block)
    li_link_to(*args, id_prefix: "subnav-", **options, &block)
  end

  def li_link_to(*args, id: nil, id_prefix: nil, **options, &block)
    klass = options.delete(:class)
    text = args.first if args.size == 2
    id = text.downcase.gsub(/[^a-z ]/, "").parameterize if text.present? && id.blank?
    id = id_prefix.to_s + id.to_s

    link_to(*args, id: id, class: "py-1.5 px-3 #{klass}", **options, &block)
  end

  def subnav_divider
    tag.span("|", class: "text-muted select-none")
  end

  # @rbs strip_trailing_period: bool -- If true, remove the period at the end of the text, for showing it inside another
  #   sentence. Text like "." or "..." is left alone.
  def format_text(text, references: DText.preprocess([text]), strip_trailing_period: false, **options)
    if strip_trailing_period
      text = text.strip.sub(/(?<=[^.])\.\z/, "").strip
    end

    DText.new(text, **options).format_text(references:)
  end

  def time_tag(content, time, **options)
    datetime = time.strftime("%Y-%m-%dT%H:%M%:z")

    tag.time content || datetime, datetime: datetime, title: time.to_fs, **options
  end

  def duration_to_hhmmss(seconds)
    hh = seconds.div(1.hour)
    mm = (seconds.seconds - hh.hours.seconds).div(1.minute)
    ss = "%.2d" % (seconds % 1.minute)

    if seconds >= 1.hour
      "#{hh}:#{mm}:#{ss}"
    elsif seconds >= 1.second
      "#{mm}:#{ss}"
    else
      "0:01"
    end
  end

  def duration_to_hhmmssms(seconds)
    seconds = seconds.round(3)
    hh = seconds.div(1.hour).to_s
    mm = seconds.div(1.minute).to_s
    ss = "%.2d" % (seconds % 1.minute)
    ms = ("%.3f" % (seconds % 1.second)).delete_prefix("0.")

    if seconds >= 1.hour
      mm = "%.2d" % (seconds % 1.hour).div(1.minute)
      "#{hh}:#{mm}:#{ss}.#{ms}"
    else
      "#{mm}:#{ss}.#{ms}"
    end
  end

  def humanized_number(number, million: "M", thousand: "k")
    if number >= 1_000_000
      format("%.1f#{million}", number / 1_000_000.0)
    elsif number >= 10_000
      "#{number / 1_000}#{thousand}"
    elsif number >= 1_000
      format("%.1f#{thousand}", number / 1_000.0)
    else
      number.to_s
    end
  end

  def humanized_time(time)
    if time.nil?
      tag.em(tag.time("unknown"))
    elsif time.past?
      if time > 1.day.ago
        human_time = time_ago_in_words(time).gsub(/about|over|less than|almost/, "")
        time_tag("#{human_time} ago", time)
      elsif time >= Time.zone.now.beginning_of_year
        time_tag(time.strftime("%B #{time.day.ordinalize}"), time)
      else
        time_tag(time.strftime("%B #{time.day.ordinalize}, %Y"), time)
      end
    elsif time.future?
      if time < 1.day.from_now
        time_tag("in #{time_ago_in_words(time)}", time)
      else
        time_tag(time.strftime("%B #{time.day.ordinalize}, %Y"), time)
      end
    end
  end

  def time_ago_in_words_tagged(time, compact: false)
    if time.nil?
      tag.em(tag.time("unknown"))
    elsif time.past?
      if compact
        text = time_ago_in_words(time)
        text = text.gsub(/almost|about|over/, "").strip
        text = text.gsub(/less than a/, "<1")
        text = text.gsub(/ minutes?/, "m")
        text = text.gsub(/ hours?/, "h")
        text = text.gsub(/ days?/, "d")
        text = text.gsub(/ months?/, "mo")
        text = text.gsub(/ years?/, "y")
        klass = "compact-timestamp"
      else
        text = time_ago_in_words(time) + " ago"
        klass = ""
      end

      time_tag(text, time, class: klass)
    elsif time.future?
      if compact
        text = distance_of_time_in_words(Time.now, time)
        text = text.gsub(/almost|about|over/, "").gsub(/less than a/, "<1").strip
        time_tag(text, time)
      else
        time_tag("in " + distance_of_time_in_words(Time.now, time), time)
      end
    end
  end

  def compact_time(time)
    time_tag(time.strftime("%Y-%m-%d %H:%M"), time)
  end

  def external_link_to(url, text = url, truncate: nil, strip: false, **link_options, &block)
    text = capture { yield } if block_given?
    text = text.gsub(%r{\Ahttps?://}i, "") if strip == :scheme
    text = text.gsub(%r{\Ahttps?://(?:www\.)?}i, "") if strip == :subdomain
    text = text.truncate(truncate) if truncate

    if url =~ %r{\Ahttps?://}i
      link_to text, url, rel: "external noreferrer nofollow", **link_options
    else
      url
    end
  end

  # Linkify http(s) URLs in plain text while preserving surrounding text and newlines.
  #
  # @rbs text: String -- The raw text.
  # @rbs max_urls: Integer? -- If set, return plain text without linkifying when there are more than this many URLs.
  # @rbs return: String -- HTML-safe string with linkified URLs, or plain text for ERB to escape.
  def linkify_urls(text, max_urls: nil)
    text = text.to_s
    return text if max_urls && text.scan(Danbooru::URL::TEXT_URL_REGEX).size > max_urls

    safe_join(text.split(/(#{Danbooru::URL::TEXT_URL_REGEX})/o).map.with_index { |part, i| i.odd? ? external_link_to(part) : part })
  end

  def link_to_search(tag, **options)
    link_to tag.pretty_name, posts_path(tags: tag.name), class: tag_class(tag), **options
  end

  def link_to_wiki(text, title = text, classes: nil, **options)
    title = "~#{title}" if title =~ /\A\d+\z/
    link_to text, wiki_page_path(title), class: "wiki-link #{classes}", **options
  end

  def link_to_wiki_or_artist(tag, classes: nil, **options)
    classes = "#{tag_class(tag)} #{classes}"

    if tag.artist?
      link_to tag.name, show_or_new_artists_path(name: tag.name), class: "wiki-link #{classes}", **options
    else
      link_to_wiki(tag.name, classes: classes, **options)
    end
  end

  # @rbs tags: Array[Tag] -- The tags to list.
  # @rbs more_url: String? -- The link to the full list. If given, the list is truncated to `max` tags.
  # @rbs max: Integer -- The most tags to list before truncating the list.
  # @rbs return: String -- A sentence of links to the tags, ending with an "N more" link if the list is truncated.
  def link_to_tags(tags, more_url: nil, max: 10)
    return to_sentence(tags.map { |t| link_to_wiki_or_artist(t) }) if more_url.blank? || tags.size <= max

    # Show one less tag to make room for the "N more" link.
    visible_tags = tags.first(max - 1)
    links = visible_tags.map { |t| link_to_wiki_or_artist(t) }
    to_sentence(links + [link_to("#{tags.size - visible_tags.size} more", more_url)])
  end

  def link_to_media_asset(media_asset, url: media_asset, classes: nil, **options)
    duration_text = media_asset.duration.present? ? " (#{duration_to_hhmmss(media_asset.duration)})" : ""
    size_text = "#{media_asset.image_width}x#{media_asset.image_height}"
    file_text = "#{number_to_human_size(media_asset.file_size)} .#{media_asset.file_ext}"

    link_to("#{file_text}, #{size_text}#{duration_text}", url, class: classes, **options)
  end

  def link_to_user(user, text = nil, url: user, classes: nil, **options)
    return "anonymous" if user.blank?

    user_class = "user user-#{user.level_string.downcase} #{classes}".strip
    user_class += " user-banned" if user.is_banned?

    text = user.pretty_name if text.blank?
    data = { "user-id": user.id, "user-name": user.name, "user-level": user.level }
    link_to(text, url, class: user_class, data: data)
  end

  def embed_wiki(title, classes: nil, **options)
    wiki = WikiPage.undeleted.find_by(title: title)
    text = wiki&.dtext_body&.format_text
    tag.div(text, class: "prose #{classes}".strip, **options)
  end

  # Generates a captcha widget inside a form.
  def captcha_tag(...)
    CaptchaService.new.captcha_tag(...)
  end

  def quick_search_form_for(attribute, url, name, autocomplete: nil, redirect: false, &block)
    search_form_for(url, classes: "quick-search-form one-line-form py-1.5 px-3 md:w-180px w-full") do |f|
      out  = f.input attribute, label: false, placeholder: "Search #{name}", input_html: { "id": nil, "data-autocomplete": autocomplete, "data-shortcut": "q" }
      out += tag.input type: :hidden, name: :redirect, value: redirect
      out += capture { yield f } if block_given?
      out
    end
  end

  def search_form_for(url, attribute: :search, classes: "inline-form", method: :get, &block)
    defaults = { required: false }
    html_options = { autocomplete: "off", novalidate: true, class: "search-form #{classes}" }

    simple_form_for(attribute, method: method, url: url, defaults: defaults, html: html_options) do |f|
      out = "".html_safe
      out += tag.input(type: :hidden, name: :limit, value: params[:limit]) if params[:limit].present?
      out += capture { yield f } if block_given?
      out
    end
  end

  # Build a form for creating or editing a record.
  #
  # @rbs model: untyped -- the record to edit, or a symbol for a form without a record
  # @rbs validate: bool -- whether the browser checks the fields before submitting the form
  # @rbs errors: Symbol -- where to show the errors if the record failed validation: `:form` to list them above the form,
  #   `:field` to show them under each field (errors that don't belong to a visible field are still listed above the
  #   form), or `:none` to not show them, for when another form on the page does.
  # @rbs **options: untyped -- options passed to `simple_form_for`
  # @rbs return: ActiveSupport::SafeBuffer
  def edit_form_for(model, validate: false, errors: :form, warning_notice: true, formatted_errors: false, **options, &block)
    options[:html] = { autocomplete: "off", novalidate: !validate, **options[:html].to_h }
    options[:authenticity_token] = true if options[:remote] == true

    simple_form_for(model, builder: Danbooru::FormBuilder, errors: errors, **options) do |form|
      # Render the fields first, to find out which errors they show.
      fields = capture(form, &block)

      if errors != :none && model.try(:errors).try(:any?)
        messages = form.form_errors.map(&:full_message)
        error_msg = formatted_errors ? format_messages(messages) : messages.join("; ")
        concat tag.div(format_text(error_msg), class: "notice notice-error notice-small prose") if messages.present?

        # Don't repeat the error in the popup notice. The layout is rendered after the form, so it sees this.
        flash.delete(:notice)
      end

      if warning_notice && model.try(:warnings).try(:any?)
        warning_msg = formatted_errors ? format_messages(model.warnings.full_messages) : model.warnings.full_messages.join("; ")
        concat tag.div(format_text(warning_msg), class: "notice notice-info notice-small prose")
      end

      concat fields
    end
  end

  # Join messages as DText, as a list if there's more than one.
  #
  # @rbs messages: Array[String]
  # @rbs return: String
  def format_messages(messages)
    messages = messages.map { |e| "* #{e}" } if messages.count > 1
    messages.join("\n")
  end

  def table_for(...)
    table = TableBuilder.new(...)
    render "table_builder/table", table: table
  end

  def halloween?
    date = Time.zone.today
    Danbooru.config.enable_easter_eggs?.to_s.truthy? && date.month == 10 && date.day == 31
  end

  def christmas?
    date = Time.zone.today
    Danbooru.config.enable_easter_eggs?.to_s.truthy? && date.month == 12 && date.day.in?(24..25)
  end

  def body_attributes(current_user, params, current_item, exception)
    if exception
      controller_param = "static"
      action_param = "error"
      layout = nil
      extra_attributes = {} #: Hash[untyped, untyped]
    else
      controller_param = params[:controller].parameterize.dasherize
      action_param = params[:action].parameterize.dasherize
      layout = controller.class.send(:_layout)
      extra_attributes = current_item_data_attributes(current_item)
    end

    {
      lang: "en",
      class: "c-#{controller_param} a-#{action_param} flex flex-col",
      spellcheck: "false",
      data: {
        "controller": controller_param,
        "action": action_param,
        "layout": layout,
        "current-user-save-data": CurrentUser.save_data,
        "beta-features": BetaFeature.enabled_features(cookies).map(&:name).join(" "),
        **data_attributes_for(current_user, "current-user", USER_DATA_ATTRIBUTES),
        **data_attributes_for(cookies, "cookie", COOKIE_DATA_ATTRIBUTES),
        **extra_attributes,
      },
    }
  end

  def current_item_data_attributes(current_item)
    if current_item.present? && current_item.respond_to?(:html_data_attributes) && current_item.respond_to?(:model_name)
      model_name = current_item.model_name.singular.dasherize
      model_attributes = current_item.html_data_attributes
      data_attributes_for(current_item, model_name, model_attributes)
    else
      {}
    end
  end

  def data_attributes_for(record, prefix = "data", attributes = record.html_data_attributes)
    attributes.to_h do |attr|
      if attr.is_a?(Array)
        name = attr.map { |sym| sym.to_s.dasherize.delete("?") }.join("-")
        value = record
        attr.each do |sym|
          value = value.send(sym)
          if value.nil?
            break
          end
        end
      elsif record.respond_to?(attr)
        name = attr.to_s.dasherize.delete("?")
        value = record.send(attr)
      else
        name = attr.to_s.dasherize.delete("?")
        value = record[attr]
      end

      if value.is_a?(Time)
        value = value.strftime("%Y-%m-%dT%H:%M:%S.%6N%:z")
      elsif value.nil?
        value = "null"
      end

      if prefix.blank?
        [:"#{name}", value]
      else
        [:"#{prefix}-#{name}", value]
      end
    end
  end

  def page_title(title = nil, suffix: "| #{Danbooru.config.app_name}")
    if title.present?
      content_for(:page_title) { "#{title} #{suffix}".strip }
    elsif content_for(:page_title).present?
      content_for(:page_title)
    elsif params[:action] == "index"
      "#{params[:controller].titleize} #{suffix}"
    elsif params[:action] == "show"
      "#{params[:controller].singularize.titleize} #{suffix}"
    elsif params[:action] == "new"
      "New #{params[:controller].singularize.titleize} #{suffix}"
    elsif params[:action] == "edit"
      "Edit #{params[:controller].singularize.titleize} #{suffix}"
    elsif params[:action] == "search"
      "Search #{params[:controller].titleize} #{suffix}"
    else
      "#{Danbooru.config.app_name}/#{params[:controller]}"
    end
  end

  def meta_description(description = nil)
    if description.present?
      content_for(:meta_description) { description }
    elsif content_for(:meta_description).present?
      content_for(:meta_description)
    end
  end

  # Set the URL used in the <link rel="canonical" href="..."> tag for the
  # current page. If no URL is given, return the current canonical URL.
  def seo_canonical_url(url = nil, root_url: Danbooru.config.canonical_url)
    if url.present? && url.starts_with?("/")
      content_for(:seo_canonical_url) { root_url.chomp("/") + url }
    elsif url.present?
      content_for(:seo_canonical_url) { url }
    elsif content_for(:seo_canonical_url).present?
      content_for(:seo_canonical_url)
    else
      page = request.params[:page] unless request.params[:page].to_s.to_i == 1
      root_url.chomp("/") + current_page_path(page: page, limit: nil)
    end
  end

  def noindex
    content_for(:html_header, tag.meta(name: "robots", content: "noindex"))
  end

  def atom_feed_tag(title, url = {})
    content_for(:html_header, auto_discovery_link_tag(:atom, url, title: title))
  end
end
