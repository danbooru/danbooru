# frozen_string_literal: true

# @see Source::URL::Zerochan
# @see https://www.zerochan.net/api
module Source
  class Extractor
    class Zerochan < Source::Extractor
      def image_urls
        if parsed_url.image_url?
          [parsed_url.full_image_url]
        else
          [api_response[:full]].compact
        end
      end

      def tags
        api_response[:tags].to_a.map do |tag|
          [tag, "https://www.zerochan.net/#{Danbooru::URL.escape(tag).gsub("%20", "+")}"]
        end
      end

      def work_id #: String?
        parsed_url.work_id || parsed_referer&.work_id
      end

      def api_url #: String?
        "https://www.zerochan.net/#{work_id}?json" if work_id.present?
      end

      memoize def api_response
        parsed_get(api_url) || {}
      end

      def http
        super.headers("User-Agent": "#{Danbooru.config.canonical_app_name}/#{Rails.application.config.x.git_hash} (#{credentials[:user_id]})").cookies(z_id: credentials[:user_id], z_hash: credentials[:session_cookie])
      end
    end
  end
end
