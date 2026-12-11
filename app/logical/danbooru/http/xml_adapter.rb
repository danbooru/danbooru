# frozen_string_literal: true

module Danbooru
  class Http
    # Parses XML responses, but only when the caller asks for it with `response.parse(:xml)`. It's not registered for any
    # content type because `Hash.from_xml` is too slow to use on responses from untrusted sites.
    class XmlAdapter < HTTP::MimeType::Adapter
      def self.register
        HTTP::MimeType.register_adapter :xml, self
      end

      def decode(str)
        Hash.from_xml(str).with_indifferent_access
      end
    end
  end
end
