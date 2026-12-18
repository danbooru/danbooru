# Run the system tests in one browser. Use TEST=<path> to run one file. Don't add a line number, because Rails then
# runs that test in every browser. See `run_in` in test/application_system_test_case.rb.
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

    desc "Run the system tests in WebKit"
    task webkit: "test:prepare" do
      Rails::TestUnit::Runner.run_from_rake("test", [ENV.fetch("TEST", "test/system"), "-i", "/::Webkit#/"])
    end
  end
end
