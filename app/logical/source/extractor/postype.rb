# frozen_string_literal: true

# @see Source::URL::Postype
class Source::Extractor::Postype < Source::Extractor
  def image_urls
    if parsed_url.full_image_url.present?
      [parsed_url.full_image_url]
    elsif parsed_url.image_url?
      [parsed_url.to_s]
    else
      html = artist_commentary_desc.to_s.parse_html
      html.css("figure img").pluck("src").map { |url| Source::URL.parse(url).try(:full_image_url) || url }
    end
  end

  def profile_url
    # https://www.postype.com/profile/@fq7uvp
    profile_page_url
  end

  def profile_urls
    # https://www.postype.com/@fruitsnoir
    # https://www.postype.com/profile/@fq7uvp
    [blog_url, profile_page_url].compact_blank
  end

  def display_name
    post.dig(:profile, :nickname)
  end

  def username
    parsed_url.username || parsed_referer&.username || post.dig(:profile, :hash)
  end

  def blog_name #: String?
    parsed_url.blogname || parsed_referer&.blogname || post.dig(:channel, :name)
  end

  def published_at
    Time.at(post[:firstPublishedAt]).utc if post[:firstPublishedAt].is_a?(Integer)
  end

  def artist_commentary_title
    post[:title]
  end

  def artist_commentary_desc
    subtitle = post[:subTitle].presence
    content = post_content.dig(:data, :html) || post_content_from_html
    return content unless subtitle
    "<p>#{CGI.escapeHTML(subtitle)}</p>#{content}"
  end

  def dtext_artist_commentary_desc
    return "" if artist_commentary_desc.to_s.parse_html.tap { it.css("section, script").remove }.text.blank?

    DText.from_html(artist_commentary_desc, base_url: "https://www.postype.com") do |element|
      case element.name
      # <a target="_blank" href="https://d2ufj6gm1gtdrc.cloudfront.net/2024/02/24/03/14/b74199027c683bb5b66e8a1bb1d5b7b1.png?w=1200&amp;q=90" data-width="751" data-height="553" data-caption="" class="photo" data-full-path="https://d2ufj6gm1gtdrc.cloudfront.net/2024/02/24/03/14/b74199027c683bb5b66e8a1bb1d5b7b1.png?w=1200&amp;q=90" style="width: 700px; height: 515.446px; margin-left: 0px;"><img src="https://d2ufj6gm1gtdrc.cloudfront.net/2024/02/24/03/14/b74199027c683bb5b66e8a1bb1d5b7b1.png?w=1200&amp;q=90" alt=""></a>
      in "a" if element.children.any? { it.name == "img" } && element.next&.name == "a" && element.next.children.any? { it.name == "img" }
        element.after("<br>")

      # <img src="https://d2ufj6gm1gtdrc.cloudfront.net/2024/02/24/03/14/b74199027c683bb5b66e8a1bb1d5b7b1.png?w=1200&amp;q=90" alt="">
      in "img"
        element["alt"] = "[image]"

      # <section class="pay pay-purchase">
      in "section" if element.classes.include?("pay")
        element.content = nil

      in "div" if element.classes.include?("membership-only")
        element.content = nil

      else
        nil
      end
    end
  end

  def tags
    post[:tags].to_a.map do |tag|
      [tag, "https://www.postype.com/search?options_tags=1&keyword=#{Danbooru::URL.escape(tag)}"]
    end
  end

  def blog_url #: String?
    "https://www.postype.com/@#{blog_name}" if blog_name.present?
  end

  def profile_page_url #: String?
    "https://www.postype.com/profile/@#{username}" if username.present?
  end

  def post_id #: String?
    parsed_url.post_id || parsed_referer&.post_id
  end

  def http
    super.cookies(PSE3: credentials[:session_cookie]).headers(Referer: "https://postype.com")
  end

  # Postype doesn't reject expired cookies, it treats the user as logged out instead. The post page includes the
  # logged in user's settings when the cookie works:
  #
  #   {"id":7898141,"email":"...","currentProfile":{...},"useContentsBlind":false,"adultReadable":true,...}
  def update_credentials!(response, **metadata)
    return if site_credential.nil?
    return super unless response.status.success?
    return unless response.mime_type == "text/html"

    case response.to_s[/\\?"adultReadable\\?":(true|false)/, 1]
    in "true"
      site_credential.success!(**metadata)
    in "false" # The "Viewing adult content by foreigners" setting is disabled.
      site_credential.error!(:invalid, **metadata)
    in nil if response.to_s.include?('href="/login"') # Logged out: <a class="..." href="/login">로그인</a>
      site_credential.error!(:expired, **metadata)
    in nil # Not a page that shows whether we're logged in.
      nil
    end
  end

  memoize def post_content
    api_url = "https://www.postype.com/api/post/content/#{post_id}" if post_id.present?
    parsed_get(api_url) || {}
  end

  memoize def post
    api_url = "https://api.postype.com/api/v1/posts/#{post_id}" if post_id.present?
    parsed_get(api_url) || {}
  end

  def page
    parsed_get(page_url)
  end

  memoize def post_content_from_html
    script = page&.css("body script").to_a.find { |script| script.text =~ /self.__next_f.push\(.*post-content*/ }
    return nil unless script.present?
    script_text = script.text[/self.__next_f.push\(\[1,(".*")\]\)$/, 1]
    script_text.to_s.parse_json
  end
end
