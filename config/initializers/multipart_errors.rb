# Raise the same error for malformed multipart forms as for other malformed params. Rack::MethodOverride and Rails both
# handle QueryLimitError, but not Rack's multipart errors.
Rack::Multipart.singleton_class.prepend(Module.new do
  def parse_multipart(...)
    super
  rescue Rack::Multipart::Error, Rack::Multipart::MultipartPartLimitError, Rack::Multipart::MultipartTotalPartLimitError => e
    # MultipartPartLimitError is an Errno::EMFILE, which adds a misleading prefix to the message.
    raise Rack::QueryParser::QueryLimitError, e.message.delete_prefix("Too many open files - ")
  end
end)
