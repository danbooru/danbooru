# Raise the same error for malformed multipart forms as for other malformed params. Rack::MethodOverride and Rails both
# handle QueryLimitError, but not Rack's multipart errors.
Rack::Multipart.singleton_class.prepend(Module.new do
  def parse_multipart(...)
    super
  rescue Rack::Multipart::Error, Rack::Multipart::MultipartPartLimitError, Rack::Multipart::MultipartTotalPartLimitError => e
    # MultipartPartLimitError is an Errno::EMFILE, which adds a misleading prefix to the message.
    raise Rack::QueryParser::QueryLimitError, e.message.delete_prefix("Too many open files - ")
  rescue NoMethodError => e
    # XXX Rack calls `nil + 1` on a Content-Disposition header without a semicolon. Let other NoMethodErrors through. Remove
    # this once https://github.com/rack/rack/pull/2566 is released.
    raise unless e.name == :+ && e.receiver.nil?
    raise Rack::QueryParser::QueryLimitError, "multipart Content-Disposition header has no parameters"
  end
end)
