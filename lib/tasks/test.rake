# Run the system tests in one browser. `bin/rails test:system` runs them in every browser. Use TEST=<path> to run one
# file, e.g. `bin/rails test:system:firefox TEST=test/system/api_keys_test.rb`. Don't add a line number: Rails then
# runs that test in every browser. Use `bin/rails test <file>:<line>` for that. See `run_in` in
# test/application_system_test_case.rb.
namespace :test do
  namespace :system do
    desc "Run the system tests in Chromium"
    task chromium: "test:prepare" do
      Rails::TestUnit::Runner.run_from_rake("test", [ENV.fetch("TEST", "test/system"), "-i", "/::Chromium#/"])
    end

    desc "Run the system tests in Firefox"
    task firefox: "test:prepare" do
      Rails::TestUnit::Runner.run_from_rake("test", [ENV.fetch("TEST", "test/system"), "-i", "/::Firefox#/"])
    end
  end
end
