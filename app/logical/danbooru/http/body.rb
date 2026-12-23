# frozen_string_literal: true

# A response body that isn't downloaded until it's read. It's decompressed and checked against the max size as it's
# read. A body that won't be read has to be closed, or the connection stays open until it's garbage collected.
module Danbooru
  class Http
    class Body
      # @rbs source: Adapter::Source -- Where to read the body from, as it was sent by the server.
      # @rbs headers: Hash[String, String] -- The response headers.
      # @rbs max_size: Integer -- The max size of the body, after decompression.
      # @rbs encoding: Encoding -- The encoding of the string returned by `to_s`.
      # @rbs return: void
      def initialize(source, headers:, max_size:, encoding:)
        @source = source
        @decoder = MaxSize.new(max_size:, headers:)
        @encoding = encoding
        @string = nil #: String?
        @closed = false
      end

      # Download the body, and yield each piece as it arrives. It isn't kept in memory, so this only works once.
      #
      # @rbs &: (String piece) -> void
      # @rbs return: void
      # @raise [FileTooLargeError] If the body is larger than the max size.
      # @raise [DecompressionError] If the body can't be decompressed.
      # @raise [Faraday::Error] If the connection fails or times out.
      def each_chunk(&)
        raise IOError, "The response body was already read or closed" if @closed

        while (chunk = @source.read)
          @decoder.decode(chunk, &)
        end
      ensure
        close
      end

      # @rbs return: String -- The whole body, or an empty string if it was closed or read with `each_chunk`.
      # @raise (see #each_chunk)
      def to_s
        return @string || "" if @closed

        string = +"".b
        each_chunk { |piece| string << piece }
        @string = string.force_encoding(@encoding)
      end

      def close #: void
        return if @closed

        @closed = true
        @decoder.close
        @source.close
      end
    end
  end
end
