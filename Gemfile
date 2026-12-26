source "https://rubygems.org/"

ruby "~> 4.0.10"

gem "rails", "~> 8"
gem "json", "~> 3"
gem "pg", "~> 1"
gem "simple_form", "~> 5"
gem "sanitize", "~> 7"
gem "ruby-vips", "~> 2", require: false # Used by bin/image.
gem "diff-lcs", "~> 2", require: false
gem "bcrypt", "~> 3", require: "bcrypt"
gem "aws-sdk-sqs", "~> 1", require: false
gem "responders", "~> 3"
gem "dtext_rb", path: "lib/dtext_rb", require: "dtext"
gem "memoist", "~> 0.16"
gem "bootsnap", "~> 1", require: false
gem "addressable", "~> 2"
gem "activemodel-serializers-xml", "~> 1"
gem "shakapacker", "~> 10"
gem "rake", "~> 13"
gem "redis", "~> 6"
gem "builder", "~> 3"
# gem 'did_you_mean' # github.com/yuki24/did_you_mean/issues/117
gem "puma", "~> 8"
gem "scenic", "~> 1"
gem "http", "~> 6"
gem "pundit", "~> 2"
gem "mail", "~> 2"
gem "nokogiri", "~> 1"
gem "view_component", "~> 4"
gem "tzinfo-data", "~> 1"
gem "hsluv", "~> 1"
gem "google-cloud-bigquery", "~> 1", require: false
gem "google-cloud-storage", "~> 1", require: false
gem "clockwork", "~> 4"
gem "puma_worker_killer", "~> 1"
gem "rack-timeout", "~> 0.7", require: "rack/timeout/base"
gem "rackup", "~> 2"
gem "ffi", "~> 1"
gem "rbtrace", "~> 0.5", require: false # Use `bin/rbtrace --exec` or `RUBYOPT=-rrbtrace` to enable.
gem "good_job", "~> 4"
gem "crass", "~> 1"
gem "public_suffix", "~> 7"
gem "debug", "~> 1", require: false # Loaded in development and tests by config/initializers/debug.rb.
gem "faker", "~> 3", require: false
gem "resolv", "~> 0.7"
gem "rover-df", "~> 1"
gem "ffi-libarchive", "~> 1", require: false # Used by bin/archive.
gem "pry-rails", "~> 0.3"
gem "drb", "~> 2"
gem "net-sftp", "~> 4", require: false
gem "rbnacl", "~> 7", require: false
gem "x25519", "~> 1", require: false
gem "bcrypt_pbkdf", "~> 1", require: false
gem "connection_pool", "~> 3"
gem "rotp", "~> 6"
gem "rqrcode", "~> 3"
gem "abbrev", "~> 0.1"
gem "rubyzip", "~> 3", require: false # Used by bin/archive.
gem "webrick", "~> 1"
gem "useragent", "~> 0.16"
gem "dotenv-rails", "~> 3", require: false # This is loaded in application.rb
gem "benchmark", "~> 0.5"
gem "thor", "~> 1"
gem "ed25519", "~> 1.4", require: false

# Transitive dependencies that handle untrusted input. They're only listed because Renovate doesn't open security PRs
# for gems that aren't in the Gemfile.
gem "date", "~> 3", require: false
gem "http-cookie", "~> 1", require: false
gem "llhttp", "~> 0.6", require: false
gem "rack", "~> 3", require: false
gem "rack-session", "~> 2", require: false
gem "rexml", "~> 3", require: false
gem "uri", "~> 1", require: false

group :development do
  gem "rubocop", "~> 1", require: false
  gem "rubocop-rails", "~> 2", require: false
  gem "rubocop-factory_bot", "~> 2", require: false
  gem "rubocop-performance", "~> 1", require: false
  gem "bundler-audit", "~> 0.9", require: false
  gem "steep", "~> 2.2", require: false
  gem "rbs_rails", "~> 0.13", require: false
  # gem 'meta_request'
  gem "rack-mini-profiler", "~> 5"
  gem "stackprof", "~> 0.2"
  gem "flamegraph", "~> 0.9"
  gem "memory_profiler", "~> 1"
  gem "better_errors", "~> 2", require: false # This is loaded in application.rb
  gem "binding_of_caller", "~> 2"
  gem "benchmark-ips", "~> 2", require: "benchmark/ips"
  gem "listen", "~> 3"
  gem "derailed_benchmarks", "~> 2"
end

group :test do
  gem "shoulda-context", "~> 2"
  gem "shoulda-matchers", "~> 8"
  gem "factory_bot", "~> 6"
  gem "mocha", "~> 3", require: "mocha/minitest"
  gem "simplecov", "~> 1", require: false
  gem "simplecov-cobertura", "~> 4", require: false
  gem "minitest", "~> 6"
  gem "minitest-reporters", "~> 1", require: "minitest/reporters"
  gem "mock_redis", "~> 0"
  gem "capybara", "~> 3"
  gem "capybara-playwright-driver", "~> 0.5"
  gem "playwright-ruby-client", "1.65.1", require: false
  gem "vcr", "~> 6", require: false
  gem "webmock", "~> 5", require: false
end
