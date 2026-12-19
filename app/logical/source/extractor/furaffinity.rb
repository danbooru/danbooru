# frozen_string_literal: true

class Source::Extractor
  class Furaffinity < Source::Extractor
    def self.enabled?
      # https://www.furaffinity.net/controls/settings/
      # For this strategy to work properly, in the above settings "Enable Adult Artwork" must be set to "General, Mature, Adult".
      SiteCredential.for_site("Furaffinity").present?
    end

    def image_urls
      if parsed_url.image_url? && parsed_url.work_id.blank?
        [parsed_url.to_s]
      else
        download_button = html_response&.css("#submission-options .button").to_a.find { |el| el.text == "Download" }
        partial_image = download_button&.attr("href")
        return [] unless partial_image.present?
        [Addressable::URI.join("https://d.furaffinity.net", partial_image).to_s].compact
      end
    end

    def tags
      tags = html_response&.css(".tags").to_a.map!(&:text).compact.uniq
      tags.map { |tag| [tag.strip, "https://www.furaffinity.net/search/@keywords #{tag.strip}"] }
    end

    def display_name
      html_response&.at(".c-usernameBlockSimple__displayName")&.text
    end

    def username
      parsed_url.username || parsed_referer&.username
    end

    def profile_url
      parsed_url.profile_url || parsed_referer&.profile_url || profile_url_from_page
    end

    def profile_url_from_page #: String?
      slug = html_response&.at(".submission-user-icon")&.parent&.attr(:href)
      return unless slug.present?
      Source::URL.parse(URI.join("https://www.furaffinity.net/", slug)).profile_url
    end

    def artist_commentary_title
      html_response&.at(".submission-title")&.text&.strip
    end

    def artist_commentary_desc
      html_response&.at(".submission-description .section-body")&.to_html
    end

    def dtext_artist_commentary_desc
      DText.from_html(artist_commentary_desc, base_url: "https://www.furaffinity.net")
    end

    memoize def html_response
      parsed_get(page_url)
    end

    def http
      super.cookies(a: credentials[:cookie_a], b: credentials[:cookie_b], sfw: 0)
    end
  end
end
