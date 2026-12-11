require "test_helper"

class GithubReporterTest < ActiveSupport::TestCase
  ROOT = Rails.root.to_s

  def result(name, klass: "PostTest", time: 0.1, failure: nil, source_location: ["#{ROOT}/test/unit/example_test.rb", 10], pid: 100, started_at: 0) # rubocop:disable Metrics/ParameterLists
    Minitest::Result.new(name).tap do |result|
      result.klass = klass
      result.time = time
      result.assertions = 1
      result.failures = [failure].compact
      result.source_location = source_location
      result.metadata = { pid: pid, started_at: Time.now.to_f + started_at, cpu_time: time / 2 }
    end
  end

  def assertion(message, backtrace: ["#{ROOT}/test/unit/example_test.rb:12:in 'block in <class:PostTest>'"], klass: Minitest::Assertion)
    klass.new(message).tap { it.set_backtrace(backtrace) }
  end

  def run_reporter(*results)
    @reporter.start
    results.each { @reporter.record(it) }
    @reporter.report
    [@reporter.io.string, File.read(@summary_path)]
  end

  context "GithubReporter" do
    setup do
      travel_to(Time.zone.parse("2026-01-01"))
      @summary_path = Rails.root.join("tmp/github_reporter_test_#{SecureRandom.hex}.md").to_s
      @reporter = GithubReporter.new(summary_path: @summary_path, repo: "danbooru/danbooru", commit: "abc123")
      @reporter.io = StringIO.new
    end

    teardown do
      FileUtils.rm_f(@summary_path)
    end

    should "annotate failures and list them in the summary with a command to rerun them" do
      output, summary = run_reporter(
        result("test_: Danbooru::Http, with a comma should fail. ", failure: assertion("Expected: 1\n\n```\n<b>2</b>")),
        result("test_passes"),
        result("test_skips", failure: assertion("needs ffmpeg", klass: Minitest::Skip)),
      )

      assert_equal(<<~EOS, output)
        ::error file=test/unit/example_test.rb,line=12,title=PostTest%3A Danbooru%3A%3AHttp%2C with a comma should fail (0.1s)::Expected: 1%0A%0A```%0A<b>2</b>
      EOS
      assert_includes(summary, "### 💢 1 passed · 1 failed · 1 skipped · 3 assertions · 0.00s\n")
      assert_includes(summary, %{<summary><b>PostTest</b>: Danbooru::Http, with a comma should fail (0.10s) · <a href="https://github.com/danbooru/danbooru/blob/abc123/test/unit/example_test.rb#L12">example_test.rb:12</a></summary>})
      assert_includes(summary, "````\nExpected: 1\n\n```\n<b>2</b>\n````\n")
      assert_includes(summary, "bin/rails test test/unit/example_test.rb:12\n")
      assert_includes(summary, "| 1 | needs ffmpeg |")
    end

    should "show the code of the failed test, and point to the failed line in it, not in a helper" do
      line = __LINE__
      failure = assertion("failed", backtrace: [
        "#{ROOT}/test/test_helpers/upload_test_helper.rb:24:in 'assert_successful_upload'",
        "#{__FILE__}:#{line + 1}:in 'block (2 levels) in <class:GithubReporterTest>'",
      ])

      output, summary = run_reporter(result("test_fails", failure: failure, source_location: [__FILE__, line - 1]))

      assert_match(%r{\A::error file=test/unit/github_reporter_test.rb,line=#{line + 1},}, output)
      assert_includes(summary, <<~EOS)
        ```ruby
        should "show the code of the failed test, and point to the failed line in it, not in a helper" do
          line = __LINE__
          failure = assertion("failed", backtrace: [ # <- failed here
      EOS
    end

    should "only show the first 50 failures" do
      output, summary = run_reporter(*51.times.map { result("test_#{it}", failure: assertion("x" * 10_000)) })

      assert_equal(50, summary.scan("<b>PostTest</b>").size)
      assert_includes(summary, "1 more failed test not shown. See the test log.")
      assert_operator(output.lines.first.size, :<, 6_000)
    end

    should "list the slowest tests, and summarize how busy the workers and CPUs were" do
      Etc.stubs(:nprocessors).returns(4)
      @reporter.stubs(:machine_cpu_times).returns([1000, 0, 4000], [2000, 400, 8000])

      _output, summary = run_reporter(
        result("test_slow", klass: "Source::Tests::URL::PumaTest", time: 22.5),
        result("test_fast", time: 0.25, started_at: 22.5),
        result("test_medium", klass: "TagTest", time: 3.0, pid: 200, started_at: 1),
      )

      assert_includes(summary, "| 22.50s | 87.4% | 1 | PumaTest |")
      assert_includes(summary, "| 22.50s | 87.4% | Test_slow | [example_test.rb:10](https://github.com/danbooru/danbooru/blob/abc123/test/unit/example_test.rb#L10) |")
      assert_not_includes(summary, "| Test_fast |")
      assert_includes(summary, "Ran on 2 workers and 4 CPUs, with 25.75s of total test time.")
      assert_includes(summary, "The CPUs were 25% busy, and 10% of their time was stolen by the hypervisor.")
      assert_includes(summary, "Tests spent 50% of their time on the CPU.")
      assert_includes(summary, "Workers took up to 1.00s to start, and finished within 18.75s of each other. The last test to finish was PostTest: Test_fast (0.25s).")
    end
  end
end
