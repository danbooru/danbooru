# frozen_string_literal: true

# Limits the size of a response body, and decompresses it if it's gzipped. The limit applies to the decompressed size,
# so a small gzipped response can't expand to fill up memory. Used by {Body} to read each response body as it's
# downloaded.
module Danbooru
  class Http
    class MaxSize
      # The number of compressed bytes to inflate at a time. Gzip can expand data about 1000x, so this limits each chunk of output to about 16MB.
      INFLATE_SIZE = 16.kilobytes

      attr_reader :max_size #: Integer
      attr_reader :content_length #: Integer?
      attr_reader :inflater #: Zlib::Inflate?

      # @rbs max_size: Integer -- The max size of the body, after decompression.
      # @rbs headers: Hash[String, String] -- The response headers.
      # @rbs return: void
      def initialize(max_size:, headers:)
        gzipped = headers["Content-Encoding"].to_s.in?(%w[gzip x-gzip deflate])

        @max_size = max_size
        @content_length = headers["Content-Length"]&.to_i unless gzipped
        @inflater = Zlib::Inflate.new(32 + Zlib::MAX_WBITS) if gzipped
        @size = 0
      end

      # Decompress a chunk of the response body, and yield it in pieces.
      #
      # @rbs chunk: String -- The next chunk of the body, as it was received.
      # @rbs &: (String piece) -> void -- Called with each decompressed piece.
      # @rbs return: void
      # @raise [FileTooLargeError] If the body is larger than the max size.
      # @raise [DecompressionError] If the body can't be decompressed.
      def decode(chunk)
        # Checked when the body is read, so that responses without a body, such as HEAD requests, aren't affected.
        if !chunk.empty? && content_length.to_i > max_size
          raise FileTooLargeError, "File size too large (size: #{content_length.to_i.to_fs(:human_size)}; max size: #{max_size.to_fs(:human_size)})"
        end

        if (inflater = self.inflater).nil?
          yield add(chunk)
        else
          (0...chunk.bytesize).step(INFLATE_SIZE) do |offset|
            inflater.inflate(chunk.byteslice(offset, INFLATE_SIZE).to_s) { |piece| yield add(piece) }
          end
        end
      rescue Zlib::Error => e
        raise DecompressionError, "Couldn't decompress the response (#{e.message})"
      end

      def close #: void
        inflater&.close unless inflater&.closed?
      end

      private

      # Add the piece to the total size, and raise an error if it's now over the limit.
      #: (String piece) -> String
      def add(piece)
        @size += piece.bytesize
        raise FileTooLargeError, "File size too large (max size: #{max_size.to_fs(:human_size)})" if @size > max_size
        piece
      end
    end
  end
end
