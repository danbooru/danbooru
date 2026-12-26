# Raise the same error for malformed multipart forms as for other malformed params. Rack::MethodOverride and Rails both
# handle QueryLimitError, but not Rack's multipart errors.
Rack::Multipart.singleton_class.prepend(Module.new do
  def parse_multipart(...)
    super
  rescue Rack::Multipart::Error, Rack::Multipart::MultipartPartLimitError, Rack::Multipart::MultipartTotalPartLimitError => e
    # MultipartPartLimitError is an Errno::EMFILE, which adds a misleading prefix to the message.
    raise Rack::QueryParser::QueryLimitError, e.message.delete_prefix("Too many open files - ")
  rescue Encoding::CompatibilityError
    # XXX Rack raises this for filenames in encodings like UTF-16 or UTF-7, e.g. `filename*=UTF-16LE''x.jpg`. Remove this
    # once https://github.com/rack/rack/pull/2579 is released.
    raise Rack::QueryParser::QueryLimitError, "multipart filenames must use an ASCII-compatible encoding, like UTF-8"
  rescue NoMethodError => e
    # XXX Rack calls `nil + 1` on a Content-Disposition header without a semicolon. Let other NoMethodErrors through. Remove
    # this once https://github.com/rack/rack/pull/2566 is released.
    raise unless e.name == :+ && e.receiver.nil?
    raise Rack::QueryParser::QueryLimitError, "multipart Content-Disposition header has no parameters"
  end
end)
