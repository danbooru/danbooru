# Rails parses `Content-Type: application/json` request bodies without applying Rack's query parser limits. Enforce the
# same limits here (RACK_QUERY_PARSER_BYTESIZE_LIMIT, RACK_QUERY_PARSER_PARAMS_LIMIT, and RACK_PARAM_DEPTH_LIMIT, set in
# config/puma.rb).

def parse_json(request_body)
  bytesize_limit = Rack::Utils.default_query_parser.instance_variable_get(:@bytesize_limit)
  param_limit = Rack::Utils.default_query_parser.instance_variable_get(:@params_limit)

  if request_body.bytesize > bytesize_limit
    raise Rack::QueryParser::QueryLimitError, "request size (#{request_body.bytesize}) exceeds limit (#{bytesize_limit})"
  end

  data = ActiveSupport::JSON.decode(request_body, max_nesting: Rack::Utils.param_depth_limit)
  count_json_params(data, limit: param_limit)

  data.is_a?(Hash) ? data : { _json: data }
end

# Recursively counts all hash keys and array elements in parsed JSON, raising once the limit is exceeded. Also rejects
# names that aren't valid UTF-8, because Rails' parameter filter raises on them before any controller code runs.
def count_json_params(value, limit:, count: 0)
  children = case value
  when Hash then value.each_value
  when Array then value.each
  else return count
  end

  count += value.size
  raise Rack::QueryParser::QueryLimitError, "total number of parameters exceeds limit (#{limit})" if count > limit

  if value.is_a?(Hash) && !value.each_key.all?(&:valid_encoding?)
    raise Rack::QueryParser::InvalidParameterError, "parameter names must be valid UTF-8"
  end

  children.each { |item| count = count_json_params(item, limit: limit, count: count) }
  count
end

ActionDispatch::Request.parameter_parsers = ActionDispatch::Request.parameter_parsers.merge(json: method(:parse_json))
