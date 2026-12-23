# frozen_string_literal: true

# @see Source::URL::Opensea
module Source
  class Extractor
    class Opensea < Source::Extractor
      def image_urls
        if parsed_url.full_image_url.present?
          [parsed_url.full_image_url]
        elsif parsed_url.image_url?
          [parsed_url.to_s]
        else
          url = asset["animationUrl"] || asset["imageUrl"]
          [Source::URL.parse(url).try(:full_image_url) || url].compact
        end
      end

      def username
        creator["username"] || parsed_url.username || parsed_referer&.username
      end

      def profile_url
        "https://opensea.io/#{username}" if username.present?
      end

      def creator_public_key_url #: String?
        "https://opensea.io/#{creator["address"]}" if creator["address"].present?
      end

      def profile_urls
        [profile_url, creator_public_key_url].compact
      end

      def artist_commentary_title
        asset["name"]
      end

      def artist_commentary_desc
        asset["description"]
      end

      def dtext_artist_commentary_desc
        DText.from_plaintext(artist_commentary_desc)
      end

      memoize def creator
        address = collection.dig("owner", "address")
        return {} if address.blank?

        # The username is only in the page's redirect from the wallet address to the account.
        # accountRedirect:$R[117]={username:"Elina_E2n04n",address:"0x7c01a933e8761ddf96c2322c772fbd2527ded439"}
        script = profile_page(address)&.css("script")&.find { |s| s.text.include?("accountRedirect:") }
        username = script&.text&.slice(/accountRedirect:\$R\[\d+\]=\{username:"([a-zA-Z0-9_-]+)",address:"#{Regexp.escape(address)}"\}/, 1)

        { "address" => address, "username" => username }.compact
      end

      memoize def collection
        slug = asset.dig("collection", "slug")
        return {} if slug.blank?

        query_data(collection_page(slug)).filter_map { |data| data["collectionBySlug"] }.find { |collection| collection["owner"] } || {}
      end

      # The item is split across several query results, each with different fields.
      memoize def asset
        query_data(page).filter_map { |data| data["itemByIdentifier"] }.reduce({}) { |asset, item| asset.deep_merge(item) }
      end

      memoize def page
        http.cache(1.minute).parsed_get(page_url)
      end

      memoize def collection_page(slug)
        http.cache(1.minute).parsed_get("https://opensea.io/collection/#{slug}")
      end

      memoize def profile_page(address)
        http.cache(1.minute).parsed_get("https://opensea.io/#{address}")
      end

      # Returns the results of the GraphQL queries embedded in the page. Each result is a JSON string inside a script.
      #
      # $_TSR.p(()=>($R=>$R[58].next("{\"type\":\"next\",\"value\":{\"data\":{\"itemByIdentifier\":{\"__typename\":\"Item\",\"name\":\"願いを叶える使者\",...}}}}"))($R["tsr"]));
      #
      #: (untyped document) -> Array[untyped]
      def query_data(document)
        document&.css("script").to_a.flat_map do |script|
          script.text.scan(/\.next\(("(?:[^"\\]|\\.)*")\)/).filter_map do |(string)|
            # "<" is escaped as \x3C, which is valid in Javascript but not in JSON.
            json = string.gsub(/\\(?:x3C|.)/) { |escape| (escape == '\x3C') ? "<" : escape }.parse_json
            json.parse_json&.dig("value", "data") if json.is_a?(String)
          end
        end
      end
    end
  end
end
