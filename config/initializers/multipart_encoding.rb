# Don't let multipart forms pass non-UTF-8 strings to the app. Rack tags form fields and filenames with whatever charset
# the client gives (`Content-Type: text/plain; charset=Shift_JIS` or `filename*=UTF-16LE''x.jpg`). Ignore it, and reject
# fields that aren't valid UTF-8 or that contain NUL bytes. UploadedFilenameValidator checks the filenames.
Rack::Multipart::Parser.prepend(Module.new do
  private

  def tag_multipart_encoding(filename, _content_type, name, body)
    fields = filename ? [name] : [name, body]

    fields.compact.each do |field|
      field.force_encoding(Encoding::UTF_8)

      if !field.valid_encoding? || field.include?("\0")
        raise Rack::QueryParser::InvalidParameterError, "Form fields must be valid UTF-8 and can't contain NUL bytes."
      end
    end
  end

  # Rack calls this to get the encoding for `filename*`. Use binary, like Rack does for `filename`, because Rack raises an
  # error on filenames that aren't valid in their encoding. Rails converts them to UTF-8 afterwards.
  def find_encoding(_charset)
    Encoding::BINARY
  end
end)
