# frozen_string_literal: true

# @see Source::URL::Fanbox
module Source
  class Extractor
    class Fanbox < Source::Extractor
      def image_urls
        if parsed_url.full_image_url.present?
          [parsed_url.full_image_url]
        elsif parsed_url.candidate_full_image_urls.present?
          [parsed_url.candidate_full_image_urls.find { |url| http_exists?(url) } || url.to_s]
        elsif api_response.present?
          file_list
        else
          []
        end
      end

      def file_list
        # There's two ways files or images are returned via api:
        # https://yanmi0308.fanbox.cc/posts/1141325 (Array) vs https://www.fanbox.cc/@tsukiori/posts/1080657 (embedded)
        # Same goes for videos and files: https://naochi.fanbox.cc/posts/4657540 (Array) vs https://gomeifuku.fanbox.cc/posts/3975317 (embedded)

        return [] unless api_response.present?
        files = api_response.dig("body", "files").to_a
        files += api_response.dig("body", "images").to_a

        sortable_files = api_response.dig("body", "fileMap").to_a.pluck(1)
        sortable_files += api_response.dig("body", "imageMap").to_a.pluck(1)

        # The following is needed because imageMap/fileMap are sorted alphabetically rather than by image order
        sort_order = api_response.dig("body", "blocks").to_a.filter_map { |b| b["#{b["type"]}Id"] }.uniq
        sortable_files = sortable_files.sort_by { |f| sort_order.index(f["id"] || f["imageId"]) } if sort_order.present?

        (files + sortable_files).map { |file| file["originalUrl"] || file["url"] }.reject { |file| File.extname(file) == ".zip" } # XXX remove if we ever add a way to extract zip files from sources
      end

      def page_url
        if username.present? && illust_id.present?
          "https://#{username}.fanbox.cc/posts/#{illust_id}"
        elsif illust_id.present?
          "https://www.fanbox.cc/manage/posts/#{illust_id}"
        elsif parsed_url.image_url? && username.present?
          # Cover images
          "https://#{username}.fanbox.cc"
        end
      end

      def profile_url
        if username.present?
          "https://#{username}.fanbox.cc"
        elsif artist_id_from_url.present?
          "https://www.pixiv.net/fanbox/creator/#{artist_id_from_url}"
        end
      end

      def display_name
        api_response.dig("user", "name") || artist_api_response.dig("body", "user", "name")
      end

      def username
        parsed_url.username || parsed_referer&.username || api_response["creatorId"] || artist_api_response.dig("body", "creatorId")
      end

      def tags
        api_response["tags"].to_a.map { |tag| [tag, "https://fanbox.cc/tags/#{tag}"] }
      end

      def artist_commentary_title
        api_response["title"]
      end

      def artist_commentary_desc
        body = api_response["body"]
        return if body.blank?

        if body["text"].present?
          CGI.escapeHTML(body["text"].to_s).gsub("\n", "<br>")
        elsif body["blocks"].present?
          # Reference: https://official.fanbox.cc/posts/182757
          body["blocks"].to_a.grep(Hash).map { |block| block_to_html(block, body) }.join
        end
      end

      def dtext_artist_commentary_desc
        base_url = username.present? ? "https://#{username}.fanbox.cc" : "https://www.fanbox.cc"
        DText.from_html(artist_commentary_desc, base_url:)
      end

      # @rbs block: Hash[String, untyped] -- A block of a post in Fanbox's block format, e.g. `{ "type": "p",
      #   "text": "foo bar", "styles": [{ "type": "bold", "offset": 0, "length": 3 }], "links": [{ "offset": 4, "length": 3, "url": "https://..." }] }`.
      # @rbs body: Hash[String, untyped] -- The post body, with the maps of images, files, and embeds the blocks refer to.
      # @rbs return: String? -- The block as HTML.
      def block_to_html(block, body)
        case block["type"]
        when "p"
          "#{text_block_to_html(block)}<br>"
        when "header"
          "<h2>#{CGI.escapeHTML(block["text"].to_s)}</h2>"
        when "image"
          url = body.dig("imageMap", block["imageId"], "originalUrl")
          %{<p><img src="#{CGI.escapeHTML(url.to_s)}" alt="[image]"></p>} if url.present?
        when "file"
          file = body.dig("fileMap", block["fileId"]) || {}
          %{<p><a href="#{CGI.escapeHTML(file["url"].to_s)}">#{CGI.escapeHTML("#{file["name"]}.#{file["extension"]}")}</a></p>} if file["url"].present?
        when "url_embed"
          url_link_html(url_embed_url(body.dig("urlEmbedMap", block["urlEmbedId"])))
        when "embed"
          url_link_html(embed_url(body.dig("embedMap", block["embedId"])))
        end
      end

      # Split the text into runs of characters with the same style and link. Offsets and lengths count codepoints.
      # This is linear in the size of the text, so many styles or links can't make it quadratic.
      #: (Hash[String, untyped] block) -> String
      def text_block_to_html(block)
        text = block["text"].to_s
        styles = block["styles"].to_a.grep(Hash)
        links = block["links"].to_a.grep(Hash)

        # Count how many bold ranges start and end at each character, then sum them to get which characters are bold.
        bold_counts = Array.new(text.size + 1, 0)
        styles.select { |style| style["type"] == "bold" }.map { |style| text_range(style, text.size) }.each do |range|
          bold_counts[range.begin] += 1
          bold_counts[range.end] -= 1
        end
        is_bold = bold_counts.each_with_object([]) { |count, sums| sums << ((sums.last || 0) + count) }.map(&:positive?)

        # Fill in the URL of each linked character. Overlapping links are ignored, so each character is filled at most once.
        urls = Array.new(text.size)
        links.map { |link| [text_range(link, text.size), link["url"].to_s] }.sort_by { |range, _| range.begin }.reduce(0) do |filled_until, (range, url)|
          next filled_until if range.begin < filled_until

          urls.fill(url, range)
          range.end
        end

        runs = text.each_char.with_index.chunk { |_, i| [is_bold[i], urls[i]] }
        runs.map do |(bold, url), chars|
          html = CGI.escapeHTML(chars.map(&:first).join).gsub("\n", "<br>")
          html = "<b>#{html}</b>" if bold
          html = %{<a href="#{CGI.escapeHTML(url)}">#{html}</a>} if url.present?
          html
        end.join
      end

      # @rbs hash: Hash[String, untyped] -- A style or link, e.g. `{ "offset": 4, "length": 3 }`.
      # @rbs size: Integer -- The length of the text.
      # @rbs return: Range[Integer] -- The range of characters it covers, clamped to the text.
      def text_range(hash, size)
        first = hash["offset"].to_s.to_i.clamp(0, size)
        last = (first + hash["length"].to_s.to_i).clamp(first, size)
        first...last
      end

      # @rbs embed: Hash[String, untyped]? -- e.g. `{ "type": "html", "html": "<iframe src=\"https://embed.nicovideo.jp/watch/sm45323747\"></iframe>" }`,
      #   `{ "type": "default", "url": "https://..." }`, or `{ "type": "fanbox.post", "postInfo": { "id": "123", "creatorId": "foo" } }`.
      # @rbs return: String?
      def url_embed_url(embed)
        case embed&.dig("type")
        in "html" | "html.card"
          Nokogiri::HTML5.fragment(embed["html"].to_s).at("iframe[src], a[href]")&.then { |element| element["src"] || element["href"] }
        in "default"
          embed["url"]
        in "fanbox.post" if embed.dig("postInfo", "creatorId").present? && embed.dig("postInfo", "id").present?
          "https://#{embed.dig("postInfo", "creatorId")}.fanbox.cc/posts/#{embed.dig("postInfo", "id")}"
        else
          nil
        end
      end

      # @rbs embed: Hash[String, untyped]? -- e.g. `{ "serviceProvider": "twitter", "contentId": "1057205004723834880" }`.
      # @rbs return: String?
      def embed_url(embed)
        id = embed&.dig("contentId")
        return nil if id.blank?

        case embed["serviceProvider"]
        in "twitter"
          "https://twitter.com/i/status/#{id}"
        in "youtube"
          "https://www.youtube.com/watch?v=#{id}"
        in "vimeo"
          "https://vimeo.com/#{id}"
        in "soundcloud"
          "https://soundcloud.com/#{id}"
        in "google_forms"
          "https://docs.google.com/forms/d/e/#{id}/viewform"
        else
          nil
        end
      end

      #: (String? url) -> String?
      def url_link_html(url)
        %{<p><a href="#{CGI.escapeHTML(url.to_s)}">#{CGI.escapeHTML(url.to_s)}</a></p>} if url.present?
      end

      def illust_id #: String?
        parsed_url.work_id || parsed_referer&.work_id
      end

      def artist_id_from_url #: String?
        parsed_url.user_id || parsed_referer&.user_id
      end

      memoize def username_from_artist_id
        url = http.cache(1.minute).redirect_url("https://www.pixiv.net/fanbox/creator/#{artist_id_from_url}") if artist_id_from_url.present?
        Source::URL.parse(url).try(:username)
      end

      memoize def api_response
        url = "https://api.fanbox.cc/post.info?postId=#{illust_id}" if illust_id.present?
        parsed_get(url)&.dig(:body, :post) || {}
      end

      memoize def artist_api_response
        creator_id = parsed_url.username || parsed_referer&.username || api_response["creatorId"] || username_from_artist_id
        url = "https://api.fanbox.cc/creator.get?creatorId=#{creator_id}"
        parsed_get(url) || {}
      end

      def http
        super.headers(Origin: "https://fanbox.cc")
      end
    end
  end
end
