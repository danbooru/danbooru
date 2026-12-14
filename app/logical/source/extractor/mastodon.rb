# frozen_string_literal: true

# @see Source::URL::Mastodon
# @see https://docs.joinmastodon.org/api
class Source::Extractor
  class Mastodon < Source::Extractor
    def image_urls
      if parsed_url.image_url?
        [parsed_url.full_image_url]
      else
        api_response["media_attachments"].to_a.pluck("url")
      end
    end

    def page_url
      if username.present? && status_id.present?
        "https://#{parsed_url.domain}/@#{username}/#{status_id}"
      elsif status_id.present?
        "https://#{parsed_url.domain}/web/statuses/#{status_id}"
      end
    end

    def profile_url
      if username.present?
        "https://#{parsed_url.domain}/@#{username}"
      else
        api_response.dig("account", "url")
      end
    end

    def account_url #: String?
      "https://#{parsed_url.domain}/web/accounts/#{account_id}" if account_id.present?
    end

    def profile_urls
      [profile_url, account_url].compact
    end

    def username
      api_response.dig("account", "username") || parsed_url.username || parsed_referer&.username
    end

    def display_name
      api_response.dig("account", "display_name").presence
    end

    def account_id
      parsed_url.user_id || parsed_referer&.user_id || api_response.dig("account", "id")
    end

    def status_id #: String?
      parsed_url.work_id || parsed_referer&.work_id
    end

    def published_at
      if parsed_url.image_url?
        nil
      elsif api_response["created_at"]
        Time.iso8601(api_response["created_at"]).utc
      end
    end

    def artist_commentary_desc
      commentary = "".dup
      commentary << "<p>#{api_response["spoiler_text"]}</p>" if api_response["spoiler_text"].present?
      commentary << api_response["content"] if api_response["content"].present?
      commentary
    end

    def tags
      api_response["tags"].to_a.map do |tag|
        [tag["name"], tag["url"]]
      end
    end

    def dtext_artist_commentary_desc
      DText.from_html(artist_commentary_desc, base_url: "https://#{parsed_url.domain}") do |element|
        if element.name == "a"
          # don't include links to the toot itself.
          media_urls = api_response["media_attachments"].pluck("text_url")
          element.content = nil if element["href"].in?(media_urls)
        end
      end
    end

    def status_api_url #: String?
      "https://#{parsed_url.domain}/api/v1/statuses/#{status_id}" if status_id.present?
    end

    memoize def api_response
      response = parsed_get(status_api_url)
      response.is_a?(Hash) ? response : {}
    end

    def http
      super.headers(Authorization: "Bearer #{credentials[:access_token]}")
    end
  end
end
