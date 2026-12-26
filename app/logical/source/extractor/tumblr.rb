# frozen_string_literal: true

# @see Source::URL::Tumblr
class Source::Extractor
  class Tumblr < Source::Extractor
    def self.enabled?
      SiteCredential.for_site("Tumblr").present?
    end

    def image_urls
      if parsed_url.full_image_url.present?
        extractor = Source::Extractor.find(parsed_url.full_image_url, parent_extractor: self)
        image_url = extractor.image_page_json.dig(:ImageUrlPage, :requestedImage)
        [image_url || parsed_url.to_s]
      elsif parsed_url.candidate_full_image_urls.present?
        image_url = parsed_url.candidate_full_image_urls.find { |url| http_exists?(url) }
        [image_url || parsed_url.to_s]
      elsif parsed_url.image_url?
        [parsed_url.to_s]
      else
        assets = [] #: Array[String]

        case post[:type]
        when "photo"
          assets += post[:photos].map do |photo|
            sizes = [photo[:original_size]] + photo[:alt_sizes]
            biggest = sizes.max_by { |x| x[:width] * x[:height] }
            biggest[:url]
          end

        when "video"
          assets += [post[:video_url]].compact_blank
        end

        assets += inline_media
        assets = assets.flat_map { |url| Source::Extractor.find(url, parent_extractor: self).image_urls }
        assets.compact
      end
    end

    def page_url
      "https://#{username}.tumblr.com/post/#{work_id}" if username.present? && work_id.present?
    end

    def profile_url
      parsed_url.profile_url || blog_name_url
    end

    def profile_urls
      [blog_name_url, blog_id_url].compact
    end

    def blog_name_url #: String?
      "https://#{username}.tumblr.com" if username.present?
    end

    # The blog's permanent URL, which doesn't change when the blog is renamed.
    def blog_id_url #: String?
      "https://www.tumblr.com/blog/view/t:#{blog_id}" if blog_id.present?
    end

    # "blog": { "name": "noizave", "uuid": "t:0aY0xL2Fi1OFJg4YxpmegQ", ... }
    def blog_id #: String?
      parsed_url.blog_id || api_response.dig(:response, :blog, :uuid).to_s[/\At:([A-Za-z0-9_-]+)\z/, 1]
    end

    def published_at
      if parsed_url.image_url?
        nil
      elsif post[:timestamp]
        Time.at(post[:timestamp]).utc
      end
    end

    def artist_commentary_title
      case post[:type]
      when "text", "link"
        post[:title]

      else
        nil
      end
    end

    def artist_commentary_desc
      case post[:type]
      when "text"
        post[:body]

      when "link"
        post[:description]

      when "photo", "video"
        post[:caption]

      when "answer"
        post[:answer]

      else
        nil
      end
    end

    def tags
      post[:tags].to_a.map do |tag|
        [tag, "https://tumblr.com/tagged/#{Danbooru::URL.escape(tag)}"]
      end.uniq
    end

    # The commentary with reblogs presented as a linear list of quotes, rather than as nested quotes.
    def linear_artist_commentary_desc #: String?
      return artist_commentary_desc if post[:trail].blank?

      post[:trail].to_a.map do |item|
        post_url = "https://#{item.dig(:blog, :name)}.tumblr.com/post/#{item.dig(:post, :id)}"

        # Hack to forcibly escape raw quotes inside alt text. Necessary because Tumblr incorrectly doesn't escape quote
        # marks inside alt text in the `content_raw` attribute. The /m flag is to match alt text containing newlines.
        content = item[:content_raw].gsub(/alt="(.*?)" srcset=/m) { %{alt="#{$1.gsub('"', "&quot;")}" srcset=} }

        # https://www.tumblr.com/noizave/171237880542/test-ask
        if item[:is_root_item] && item[:is_current_item] && post[:type] == "answer"
          <<~EOS.chomp
            <blockquote>
              <p>#{post[:asking_name]} asked:</p>

              #{post[:question]}
            </blockquote>

            #{content}
          EOS
        # https://www.tumblr.com/shortgremlinman/707877745599905792/get-asked-idiot
        elsif item[:is_root_item] && !item[:is_current_item] && post[:type] == "answer"
          <<~EOS.chomp
            <blockquote>
              <p>#{post[:asking_name]} asked:</p>

              #{post[:question]}
            </blockquote>

            <blockquote>
              <p><a href="#{post_url}">#{item.dig(:blog, :name)}</a> answered:</p>

              #{content}
            </blockquote>
          EOS
        elsif item[:is_current_item]
          content
        else
          <<~EOS.chomp
            <blockquote>
              <p><a href="#{post_url}">#{item.dig(:blog, :name)}</a>:</p>

              #{content}
            </blockquote>
          EOS
        end
      end.join
    end

    def dtext_artist_commentary_desc
      # Include the tags because artists often use them to write commentary.
      tag_links = tags.map { |tag, url| %{<a href="#{CGI.escapeHTML(url)}">##{CGI.escapeHTML(tag)}</a>} }.join(" ")
      html = "#{linear_artist_commentary_desc}<p>#{tag_links}</p>"

      DText.from_html(html, base_url: "https://www.tumblr.com") do |element|
        case element.name
        # https://tmblr.co/m08AoE-xy5kbQnjed6Tcmng -> https://www.tumblr.com/phantom-miria
        in "a" if Source::URL.parse(element["href"])&.domain == "tmblr.co"
          element["href"] = Source::Extractor::URLShortener.new(element["href"]).redirect_url || element["href"]

        # <a href="https://www.tumblr.com/blog/view/professionalchaoticdumbass/707743740292382721" class="poll-row"><p>idiot.</p></a>
        in "a" if element[:class] == "poll-row"
          element.name = "li"

        # <a href="https://www.tumblr.com/blog/view/professionalchaoticdumbass/707743740292382721">See Results</a><
        in "a" if element.text == "See Results" && element.parent&.css(".poll-question").present?
          element.content = nil

        # <span class="tmblr-alt-text-helper">ALT</span>
        in "span" if element["class"] == "tmblr-alt-text-helper"
          element.content = nil

        # https://localapparently.tumblr.com/post/744819709718003712
        in "img" if element["alt"].present? && element.next&.attr(:class) == "tmblr-alt-text-helper"
          element.name = "blockquote"
          element.inner_html = <<~EOS
            <h6>Image description</h6>

            <p>#{CGI.escapeHTML(element["alt"]).gsub(/\n\n+/, "<p>").gsub("\n", "<br>")}</p>
          EOS

        # Include images inside quotes to provide context for responses.
        in "img" if element.ancestors.any? { |e| e.name == "blockquote" }
          element.name = "p"
          element.inner_html = %{<a href="#{element[:src]}">[image]</a>}

        # Skip images that don't have alt text or that aren't inside quotes
        in "img"
          element.name = "span"

        in "text" if element.text.strip == "[[MORE]]"
          element.content = nil

        else
          nil
        end
      end
    end

    memoize def post_url_from_image_html #: Source::URL?
      # https://at.tumblr.com/everythingfox/everythingfox-so-sleepy/d842mqsx8lwd
      if parsed_url.subdomain == "at"
        response = http.get(parsed_url)
        return nil if response.status != 200

        url = Source::URL.parse(response.uri)
        url if url.page_url?
      elsif parsed_url.image_url? && parsed_url.file_ext&.in?(%w[jpg png pnj gif])
        # https://compllege.tumblr.com/post/179415753146/codl-0001-c-experiment-2018%E5%B9%B410%E6%9C%8828%E6%97%A5-m3
        # https://yra.sixc.me/post/188271069189
        # The post URL may be a custom domain, so build the real Tumblr URL from the blog name and post ID instead.
        blog_name = image_page_json.dig(:ImageUrlPage, :blog, :name)
        post_id = image_page_json.dig(:ImageUrlPage, :post, :postId)
        Source::URL.parse("https://#{blog_name}.tumblr.com/post/#{post_id}") if blog_name.present? && post_id.present?
      end
    end

    # curl -H "User-Agent: Mozilla/5.0" -H "Accept: text/html" https://66.media.tumblr.com/168dabd09d5ad69eb5fedcf94c45c31a/3dbfaec9b9e0c2e3-72/s640x960/bf33a1324f3f36d2dc64f011bfeab4867da62bc8.png
    memoize def image_page
      return nil unless parsed_url.image_url?
      resp = http.cache(1.minute).headers(accept: "text/html").get(parsed_url)
      return nil if resp.code != 200 || resp.mime_type != "text/html"
      resp.parse
    end

    memoize def image_page_json
      image_page&.at("#___INITIAL_STATE___")&.text&.parse_json || {}
    end

    memoize def inline_media
      # If this post is a reblog, only include images from it, not from the parent post(s).
      comment = post[:parent_post_url].present? ? post.dig(:reblog, :comment) : artist_commentary_desc
      comment.to_s.parse_html.css("img, video source").pluck(:src)
    end

    def username
      parsed_url.blog_name || parsed_referer&.blog_name || blog_name_from_blog_id || post_url_from_image_html&.try(:blog_name) # Don't crash with custom domains
    end

    # curl -I https://www.tumblr.com/blog/view/t:7I5Cq_DolqS08wVfIm7Asg
    # Location: /thisismygirlfriendatkaguya
    # Unknown IDs redirect to the same URL in lowercase, which has no blog name.
    memoize def blog_name_from_blog_id #: String?
      return nil if parsed_url.blog_id.blank?

      response = http.no_follow.head(parsed_url.profile_url)
      location = Danbooru::URL.normalize(response.headers["Location"].to_s, base_url: "https://www.tumblr.com")
      Source::URL.parse(location)&.try(:blog_name)
    end

    memoize def work_id #: String?
      parsed_url.work_id || parsed_referer&.work_id || post_url_from_image_html&.try(:work_id)
    end

    memoize def api_response
      return {} unless self.class.enabled?
      return {} unless username.present? && work_id.present?

      params = { id: work_id, api_key: credentials[:consumer_key] }
      parsed_get("https://api.tumblr.com/v2/blog/#{username}/posts", params: params) || {}
    end

    def post
      api_response.dig(:response, :posts)&.first || {}
    end
  end
end
