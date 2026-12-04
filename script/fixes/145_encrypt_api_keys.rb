#!/usr/bin/env ruby

# Encrypt API keys that were stored before keys were encrypted.

require_relative "base"

ActiveRecord::Base.logger = nil
fix = ENV.fetch("FIX", "false").truthy?

# Encrypted keys are stored as JSON, like `{"p":"...","h":{...}}`. Unencrypted keys are base58, so they never start with `{`.
ApiKey.where.not("api_keys.key LIKE ?", "{%").find_each do |api_key|
  puts ({ id: api_key.id }).to_json
  api_key.encrypt if fix
end
