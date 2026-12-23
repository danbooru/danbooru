# frozen_string_literal: true

# @see https://dev.vk.com/ru/api/overview
# @see https://github.com/mikf/gallery-dl/blob/master/gallery_dl/extractor/vk.py
# @see svn export svn://svn.jdownloader.org/jdownloader/trunk/src/jd/plugins/hoster/VKontakteRuHoster.java
# @see Source::URL::Vk
class Source::Extractor::Vk < Source::Extractor
  def image_urls
    if parsed_url.full_image_url.present?
      [parsed_url.full_image_url]
    elsif parsed_url.image_url?
      [parsed_url.to_s]
    elsif page_type == "wall" && !repost?
      post["attachments"].to_a.flat_map do |attachment|
        case attachment["type"]
        in "photo"
          # Not `orig_photo`, because it's blurred in posts that aren't public. Ex: https://vk.com/wall194141788_4201
          # Photos from before 2012 have a width of 0 for every size, so rank those by type. Ex: https://vk.com/wall-1_3656
          sizes = attachment.dig("photo", "sizes").to_a
          url = sizes.max_by { [it["width"].to_i, %w[s m o p q r x y z w].index(it["type"]).to_i] }&.dig("url")
          [Source::URL.parse(url).try(:full_image_url) || url].compact
        in "doc"
          # https://vk.com/doc421323995_596615352?hash=ZIeBbjgzqfpjhfgsezblBJ6YfNZnz48nrEeJOyHuGI8&api=1&no_preview=1
          url = Source::URL.parse(attachment.dig("doc", "url"))
          next [] unless url.is_a?(Source::URL::Vk) && url.page_type == "doc"

          Source::Extractor.find(url, parent_extractor: self).image_urls
        else
          []
        end
      end
    elsif page_type == "photo"
      url = photo["base_src"]
      [Source::URL.parse(url).try(:full_image_url) || url].compact
    elsif page_type == "doc"
      # https://m.vk.com/doc495199190_630536868 -> https://psv4.userapi.com/c235131/u495199190/docs/d59/b94c28ecfbf7/Strakh_Pakhnet_Lyubovyu.png
      url = http.cache(1.minute).redirect_url(mobile_url, method: "GET").to_s
      [Source::URL.parse(url).try(:full_image_url) || url].compact_blank
    else
      []
    end
  end

  def profile_url
    "https://vk.com/#{username}" if username.present?
  end

  def profile_urls
    wall_url = "https://vk.com/wall#{wall_id}" if wall_id.present?
    [profile_url, wall_url].compact
  end

  def display_name
    if page_type == "wall" && author["name"].present?
      CGI.unescapeHTML(author["name"])
    elsif page_type == "wall" && author.present?
      CGI.unescapeHTML("#{author["first_name"]} #{author["last_name"]}".strip)
    elsif page_type == "photo"
      photo["author"]&.parse_html&.at("a")&.text
    end
  end

  def username
    if parsed_url.username.present?
      parsed_url.username
    elsif parsed_referer&.username.present?
      parsed_referer.username
    elsif page_type == "wall"
      author["screen_name"]
    elsif page_type == "photo"
      photo["author_href"]&.delete_prefix("/")
    end
  end

  def tags
    if page_type == "wall" && !repost?
      # "#Fullart@enigmasblog\n#Pixelart"
      CGI.unescapeHTML(post["text"].to_s).scan(%r{(?<![[:word:]&\[/|])#([[:word:]]+)(?:@([a-zA-Z0-9_.]+))?}).map do |tag, screen_name|
        [tag, hashtag_url(tag, screen_name)]
      end
    else
      []
    end
  end

  def artist_commentary_desc
    if page_type == "wall" && !repost?
      post["text"]
    elsif page_type == "photo"
      photo["desc"]
    end
  end

  # Wall posts are plain text with VK markup, with HTML characters escaped.
  def html_artist_commentary_desc #: String?
    return artist_commentary_desc unless page_type == "wall"

    # Unescape and re-escape the text, so that the escaping is consistent.
    text = CGI.escapeHTML(CGI.unescapeHTML(artist_commentary_desc.to_s))

    # [#alias|goo.gl/rqpZFN|https://goo.gl/rqpZFN], [id194141788|Andrey Tkachenko], #Fullart@enigmasblog
    text = text.gsub(%r{
      \[\#alias\|[^\[\]|]*\|(?<alias_url>[^\[\]|]+)\]
      | \[(?<target>[^\[\]|]+)\|(?<text>[^\[\]]+)\]
      | (?<![[:word:]&\[/|])\#(?<tag>[[:word:]]+)(?:@(?<screen_name>[a-zA-Z0-9_.]+))?
    }x) do
      match = Regexp.last_match

      case [match[:alias_url], match[:target], match[:tag]]

      # [#alias|instagram.com/alexsandr_...|https://instagram.com/alexsandr_volkow]
      in %r{\Ahttps?://} => url, _, _
        %{<a href="#{url}">#{url}</a>}

      # [id194141788|Andrey Tkachenko], [club111670353|Секретный гараж]
      in nil, /\A[a-zA-Z0-9_.]+\z/ => target, _
        %{<a href="https://vk.com/#{target}">#{match[:text]}</a>}

      # #Fullart@enigmasblog, #Pixelart
      in nil, nil, String => tag
        %{<a href="#{CGI.escapeHTML(hashtag_url(tag, match[:screen_name]))}">#{match[0]}</a>}

      else
        match[0]
      end
    end

    text.gsub("\n", "<br>")
  end

  def dtext_artist_commentary_desc
    DText.from_html(html_artist_commentary_desc, base_url: "https://vk.com") do |element|
      case element.name

      # Replace emoji images with actual emoji.
      in "img" if element["src"]&.starts_with?("/emoji")
        element.name = "span"
        element["src"] = nil
        element.content = element["alt"]

      # Fix outgoing links. XXX If the outgoing link is shortened, we should unshorten it too.
      # <a href="/away.php?to=https%3A%2F%2Fgoo.gl%2FrqpZFN&amp;post=-165878884_230" target="_blank" rel="noopener nofollow">https://goo.gl/rqpZFN</a>
      in "a" if element["href"]&.starts_with?("/away.php")
        element["href"] = element["to"]

      else
        nil
      end
    end
  end

  # #Fullart@enigmasblog => https://vk.com/enigmasblog/Fullart
  # #Pixelart => https://vk.com/feed?section=search&q=%23Pixelart
  def hashtag_url(tag, screen_name = nil) #: String
    if screen_name.present?
      "https://vk.com/#{screen_name}/#{Danbooru::URL.escape(tag)}"
    else
      "https://vk.com/feed?section=search&q=#{Danbooru::URL.escape("##{tag}")}"
    end
  end

  def mobile_url #: String?
    parsed_url.mobile_url || parsed_referer&.mobile_url
  end

  def page_type #: String?
    parsed_url.page_type || parsed_referer&.page_type
  end

  def id #: String?
    parsed_url.id || parsed_referer&.id
  end

  def parent_id #: String?
    parsed_url.parent_id || parsed_referer&.parent_id
  end

  def wall_id
    parsed_url.wall_id || parsed_referer&.wall_id
  end

  def repost? #: bool
    post["copy_history"].present?
  end

  # The user or group that made the post.
  #
  # { "id": 221992613, "name": "Tarry | Live2d artist", "screen_name": "tarry221992613", ... }
  # { "id": 194141788, "first_name": "Andrey", "last_name": "Tkachenko", "screen_name": "id194141788", ... }
  memoize def author
    from_id = post["from_id"].to_i

    if from_id < 0
      wall_response["groups"].to_a.find { it["id"] == -from_id } || {}
    else
      wall_response["profiles"].to_a.find { it["id"] == from_id } || {}
    end
  end

  # { "owner_id": -221992613, "from_id": -221992613, "id": 185, "text": "...", "attachments": [...], "copy_history": [...], ... }
  memoize def post
    wall_response["items"].to_a.first || {}
  end

  # The wall page loads the post with a `wall.getById` API call that is embedded in the page.
  #
  # <script>window.extend(window.cur,{"apiPrefetchCache":[{"method":"wall.getById","request":{...},"response":{"items":[...],"profiles":[...],"groups":[...]}}]});</script>
  memoize def wall_response
    script = page&.css("script")&.find { it.text.include?('{"apiPrefetchCache":') }
    json = script&.text&.strip&.slice(/\Awindow\.extend\(window\.cur,(.*)\);\z/m, 1)&.parse_json || {}
    json["apiPrefetchCache"].to_a.find { it["method"] == "wall.getById" }&.dig("response") || {}
  end

  memoize def page
    return nil unless page_type == "wall"

    # VK leaves the post data out of the page for some visitors, based on their `remixstlid` cookie. Retry as a new visitor,
    # with a new session, until it's there. Deleted and nonexistent posts have it too.
    client = http.cache(1.minute, if: ->(response) { response.status.success? && response.to_s.include?('{"apiPrefetchCache":') })
    deadline = 20.seconds.from_now
    5.times.lazy.take_while { deadline.future? }.map { client.use(:session).parsed_get(mobile_url) }.find { it.nil? || it.text.include?('{"apiPrefetchCache":') }
  end

  # { "id": "-111670353_456283040", "author": "<a href=\"/sgips\" class=\"group_link\">Секретный гараж</a>", "author_href": "/sgips", "desc": "", "base_src": "https://sun9-50.userapi.com/s/v1/ig1/...", ... }
  memoize def photo
    return {} unless page_type == "photo"

    # payload: [0, ["album-111670353_227001377", 244, 12, [{ "id": "-111670353_456283040", ... }, ...]]]
    photo_id = id.delete_prefix("photo")
    response = http.headers("X-Requested-With": "XMLHttpRequest").parsed_post("https://vk.com/al_photos.php", form: { act: "show", al: 1, photo: photo_id, list: parent_id }.compact)
    photos = response&.dig("payload", 1, 3)
    photos.is_a?(Array) ? photos.find { it["id"] == photo_id } || {} : {}
  end

  def http
    super.cookies(remixmdevice: "1920/1080/1/!").headers("User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:140.0) Gecko/20100101 Firefox/140.0", "Accept-Encoding": "identity")
  end
end
