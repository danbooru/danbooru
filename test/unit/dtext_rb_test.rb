# frozen_string_literal: true

# Run the dtext_rb gem's tests as part of the app's test suite, so they're included in CI and its test reports.
Dir[File.expand_path("../../lib/dtext_rb/test/**/test_*.rb", __dir__)].each { |file| require file }
