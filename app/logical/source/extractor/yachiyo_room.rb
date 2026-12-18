# frozen_string_literal: true

class Source::Extractor::YachiyoRoom < Source::Extractor
  def image_urls
    if parsed_url.image_url?
      [parsed_url.full_image_url]
    elsif parsed_url.page_url?
      # <meta property="og:image" content="https://yachiyo-room.com/img/prod/oekaki/1774796101015-w8euiu.png">
      image_url = Source::URL.parse(page&.at("meta[property='og:image']")&.attr(:content))
      (image_url.is_a?(Source::URL::YachiyoRoom) && image_url.image_url?) ? [image_url.full_image_url] : []
    else
      []
    end
  end

  def display_name
    return parsed_url.params["name"] if parsed_url.profile_url?

    page&.at("a[href^='/gallery?name=']")&.text if parsed_url.page_url?
  end

  def profile_url
    "https://yachiyo-room.com/gallery?name=#{Danbooru::URL.escape(display_name)}" if display_name.present?
  end

  def artist_commentary_title
    page&.at("td:contains('タイトル')")&.next_sibling&.text if parsed_url.page_url?
  end

  def artist_commentary_desc
    page&.at("td:contains('タイトル')")&.parent&.parent&.parent&.next_sibling&.text if parsed_url.page_url?
  end

  def published_at
    timestamp = Source::URL.parse(image_urls.first)&.timestamp
    Time.zone.at(timestamp / 1000) if timestamp.present?
  end

  def tags
    if parsed_url.page_url?
      return page&.search("a[href^='/gallery?tag=']").to_a.map do |a|
        [
          a.text.strip,
          "https://yachiyo-room.com#{a[:href]}",
        ]
      end
    end

    []
  end

  memoize def page
    http.cache(1.minute).parsed_get(parsed_url.page_url) if parsed_url.page_url?
  end
end
