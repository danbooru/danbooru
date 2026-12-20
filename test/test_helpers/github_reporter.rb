# A Minitest reporter that shows test results in Github Actions. It prints an annotation for each failed test, and
# writes a summary of the test run to the job summary, with the totals, each failure with the code of the failed test,
# a command to rerun the failed tests, the slowest tests, why tests were skipped, and how busy the parallel workers were.
#
# It's enabled in test_helper.rb when GITHUB_STEP_SUMMARY is set. To try it locally, run
# `GITHUB_STEP_SUMMARY=tmp/summary.md bin/rails test <file>` and read tmp/summary.md.
#
# https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands#setting-an-error-message
# https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands#adding-a-job-summary
class GithubReporter < Minitest::Reporters::BaseReporter
  include ERB::Util

  # Records which worker ran each test, when it started, and how much CPU time it used, so the reporter can tell how
  # busy the workers were, and whether tests were waiting on the CPU or on something else, like the database.
  module Metadata
    def run
      metadata[:pid] = Process.pid
      metadata[:started_at] = Time.now.to_f
      cpu_time = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID)

      super.tap { it.metadata[:cpu_time] = Process.clock_gettime(Process::CLOCK_PROCESS_CPUTIME_ID) - cpu_time }
    end
  end

  # @rbs summary_path: String -- The file to write the summary to.
  # @rbs repo: String? -- The Github repository, for linking to test files.
  # @rbs commit: String? -- The commit that was tested, for linking to test files.
  def initialize(summary_path:, repo: ENV.fetch("GITHUB_REPOSITORY", nil), commit: ENV.fetch("GITHUB_SHA", nil), **options)
    super(options)
    @summary_path = summary_path
    @repo = repo
    @commit = commit
  end

  def start
    super
    @started_at = Time.now.to_f
    @cpu_times = machine_cpu_times
  end

  def report
    super
    failed = tests.select { it.failure && !it.skipped? }

    # XXX Github only shows 10 error annotations per workflow step. The rest are listed in the summary.
    failed.each do |result|
      file, line = location(result)
      properties = { file: file, line: line, title: title(result) }.compact.map { |k, v| "#{k}=#{escape_property(v)}" }.join(",")
      io.puts "::error #{properties}::#{escape_data(result.failure.message.truncate(5_000))}"
    end

    sections = [header(failed), failure_details(failed), slowest_classes, slowest_tests, skip_reasons, footer]
    File.write(@summary_path, "#{sections.compact.join("\n\n")}\n\n", mode: "a")
  end

  private

  def header(failed)
    emoji = failed.empty? ? "✅" : "💢"
    "### #{emoji} #{tests.count(&:passed?)} passed · #{failed.size} failed · #{skips} skipped · #{pluralize(assertions, "assertion")} · #{duration(Time.now.to_f - @started_at)}"
  end

  # Shows each failure with its message and the code of the failed test. Failures are open when there are only a few,
  # so they can be read without clicking on each one. Only the first 50 are shown, because Github drops the whole summary
  # if it's over 1MB.
  def failure_details(failed)
    return if failed.empty?

    details = failed.first(50).map do |result|
      file, line = location(result)
      source = test_source(result)
      link = %{ · <a href="#{h(github_url(file, line))}">#{h("#{File.basename(file)}:#{line}")}</a>} if file
      summary = "<details#{" open" if failed.size <= 10}>\n<summary><b>#{h(result.klass)}</b>: #{h(test_name(result))} (#{duration(result.time)})#{link}</summary>"

      [summary, code_block(result.failure.message.truncate(5_000)), (code_block(source, "ruby") if source), "</details>"].compact.join("\n\n")
    end

    more = "#{pluralize(failed.size - 50, "more failed test")} not shown. See the test log." if failed.size > 50
    locations = failed.filter_map { location(it)&.join(":") }.uniq
    rerun = "Rerun the failed tests with:\n\n#{code_block("bin/rails test #{locations.join(" ")}", "sh")}" if locations.present?

    ["### Failed tests", *details, more, rerun].compact.join("\n\n")
  end

  def slowest_classes
    slowest = tests.group_by(&:klass).max_by(10) { |_klass, results| results.sum(&:time) }
    names = short_class_names(slowest.map(&:first))

    table("Slowest test classes", ["Time", "%", "Tests", "Class"], slowest.map do |klass, results|
      [duration(results.sum(&:time)), percent(results.sum(&:time)), results.size, h(names[klass])]
    end)
  end

  def slowest_tests
    slowest = tests.select { it.time >= 1 }.max_by(10, &:time)
    return "No tests took longer than 1s." if slowest.empty?

    names = short_class_names(slowest.map(&:klass))
    table("Slowest tests", ["Time", "%", "Test", "Location"], slowest.map do |result|
      file, line = location(result)
      location = file ? "[#{h("#{File.basename(file)}:#{line}")}](#{h(github_url(file, line))})" : h(names[result.klass])
      [duration(result.time), percent(result.time), h(test_name(result).truncate(80, omission: "…")), location]
    end)
  end

  def skip_reasons
    skipped = tests.select(&:skipped?)
    return if skipped.empty?

    reasons = skipped.group_by { it.failure.message }.sort_by { |message, results| [-results.size, message] }
    table(pluralize(skipped.size, "skipped test"), ["Tests", "Reason"], reasons.map { |message, results| [results.size, h(message)] })
  end

  # Summarizes how busy the workers and CPUs were, how long the workers took to start and shut down, and how far apart
  # they finished. This helps pick the number of workers:
  #
  # * If the CPUs are nearly 100% busy, more workers won't make the run faster.
  # * If tests spend little of their time on the CPU, they're waiting on something else, like the database or sleeps,
  #   so more workers than CPUs can help.
  # * If the workers are idle much of the time, the time is going to starting up, shutting down, or slow tests at the
  #   end, not to running tests.
  def footer
    return if tests.empty?

    now = Time.now.to_f
    workers = tests.group_by { it.metadata[:pid] }
    wall_time = now - @started_at
    test_time = tests.sum(&:time)
    timed = tests.select { it.metadata[:cpu_time] }
    cpu_test_time = timed.sum(&:time)
    startup = workers.values.map { |results| results.map { it.metadata[:started_at] }.min - @started_at }.max
    finished_at = workers.values.map { |results| results.map { it.metadata[:started_at] + it.time }.max }
    spread = finished_at.max - finished_at.min
    shutdown = now - finished_at.max
    last = tests.max_by { it.metadata[:started_at] + it.time }
    cpu_times = machine_cpu_times
    busy, stolen, total = cpu_times.zip(@cpu_times).map { |after, before| after - before } if cpu_times && @cpu_times

    sentences = ["Ran on #{pluralize(workers.size, "worker")} and #{pluralize(Etc.nprocessors, "CPU")}, with #{duration(test_time)} of total test time."]
    sentences << "Workers were busy #{(100 * test_time / (wall_time * workers.size)).round}% of the time." if wall_time > 0
    if total.to_i > 0
      steal = (100.0 * stolen / total).round
      sentences << "The CPUs were #{(100.0 * busy / total).round}% busy#{", and #{steal}% of their time was stolen by the hypervisor" if steal >= 1}."
    end
    sentences << "Tests spent #{(100 * timed.sum { it.metadata[:cpu_time] } / cpu_test_time).round}% of their time on the CPU." if cpu_test_time > 0
    sentences << "Workers took up to #{duration(startup)} to start, and finished within #{duration(spread)} of each other."
    sentences << "The last test to finish was #{h(last.klass)}: #{h(test_name(last))} (#{duration(last.time)})." if spread >= 10
    sentences << "Workers took #{duration(shutdown)} to shut down after the last test." if shutdown >= 1
    sentences << "Seed #{options[:seed]}." if options[:seed].present?
    sentences.join(" ")
  end

  # Returns the busy, stolen, and total CPU time of the whole machine since boot, from /proc/stat, or nil if it's not
  # available. Inside a Docker container, this is still the whole machine, including the database's container.
  #
  # "cpu  4705 356 584 3699 23 23 0 0 0 0" (user nice system idle iowait irq softirq steal guest guest_nice)
  def machine_cpu_times
    fields = File.read("/proc/stat")[/\Acpu (.*)$/, 1].to_s.split.map(&:to_i)
    return nil if fields.size < 8

    user, nice, system, idle, iowait, irq, softirq, steal = fields
    busy = user + nice + system + irq + softirq
    [busy, steal, busy + steal + idle + iowait]
  rescue Errno::ENOENT
    nil
  end

  # Returns a collapsed Markdown table. The cells must already be HTML-escaped. The first column is right-aligned,
  # because it's a number in every table.
  def table(title, headers, rows)
    rows = rows.map { |row| "| #{row.map { it.to_s.squish.gsub("|", "\\|") }.join(" | ")} |" }
    "<details>\n<summary>#{h(title)}</summary>\n\n| #{headers.join(" | ")} |\n| ---: |#{" --- |" * (headers.size - 1)}\n#{rows.join("\n")}\n\n</details>"
  end

  # Returns a fenced code block. The fence is longer than any run of backticks in the text, so the text can't end it.
  # Unlike <pre>, a code block keeps blank lines, which would end an HTML block in Markdown.
  def code_block(text, language = nil)
    fence = "`" * [3, text.scan(/`+/).map(&:size).max.to_i + 1].max
    "#{fence}#{language}\n#{text.chomp}\n#{fence}"
  end

  # Returns the code of the test, with the line that failed marked, or nil if it can't be found.
  #
  #   should "work" do
  #     assert_equal(1, 2) # <- failed here
  #   end
  def test_source(result)
    test_file, test_line = definition(result)
    lines = test_lines(test_file, test_line) if test_file
    return nil if lines.nil?

    _file, line = location(result)
    code = parse(test_file)[:lines][(lines.begin - 1)..(lines.end - 1)]
    code[line - lines.begin] += " # <- failed here" if line != test_line
    code.join("\n").strip_heredoc
  end

  # Returns the range of lines of the test that starts at the given line, or nil if it can't be found.
  #
  #   should "work" do      => up to the `end`
  #   def test_works        => up to the `end`
  #   should("work") { x }  => just this line
  def test_lines(file, line)
    last = parse(file)[:ends][line]
    (line..last) if last
  end

  # Returns the file's lines, and where each method definition or call in it ends, by the line it starts on. Like
  # `bin/rails test file:line`, this uses the parse tree to find where each test ends.
  def parse(file)
    @parsed ||= {} #: Hash[String, Hash[Symbol, untyped]]
    @parsed[file] ||= begin
      path = Rails.root.join(file).to_s
      nodes = Prism.parse_file(path).value.breadth_first_search_all { it.is_a?(Prism::CallNode) || it.is_a?(Prism::DefNode) }
      ends = nodes.group_by(&:start_line).transform_values { |starting| starting.map(&:end_line).max }

      { lines: File.readlines(path, chomp: true), ends: ends }
    rescue Errno::ENOENT
      { lines: [], ends: {}}
    end
  end

  # Shortens each class name to its shortest ending that no other class in the list shares.
  #
  # ["Source::Tests::URL::VkUrlTest", "PostTest", "PostSets::PostTest"]
  # => { "Source::Tests::URL::VkUrlTest" => "VkUrlTest", "PostTest" => "PostTest", "PostSets::PostTest" => "PostSets::PostTest" }
  def short_class_names(classes)
    classes.index_with do |klass|
      parts = klass.split("::")
      endings = (1..parts.size).map { parts.last(it).join("::") }
      endings.find { |ending| classes.one? { it == ending || it.end_with?("::#{ending}") } } || klass
    end
  end

  # Returns the file and line in the test that failed. If the failed line isn't inside the test, like when the test
  # failed inside a helper method, returns where the test is defined instead. If the test isn't defined in the repo,
  # returns the first test file in the backtrace, or nil if there isn't one.
  #
  # "/danbooru/test/unit/post_test.rb:12:in 'block in <class:PostTest>'" => ["test/unit/post_test.rb", 12]
  def location(result)
    frames = result.failure&.backtrace.to_a.map { it.match(/\A([^:]+):(\d+)/)&.captures.to_a }
    frames = frames.map { |file, line| [repo_path(file), line.to_i] }
    test_file, test_line = definition(result)

    if test_file
      lines = test_lines(test_file, test_line)
      frames.find { |file, line| file == test_file && (lines.nil? || lines.cover?(line)) } || [test_file, test_line]
    else
      frames.find { |file, _line| file&.start_with?("test/") }
    end
  end

  # Returns the file and line where the test is defined, or nil if it's not in a test file in the repo. For shoulda
  # tests, this is the `should` line.
  def definition(result)
    file, line = result.source_location
    file = repo_path(file)
    [file, line.to_i] if file&.start_with?("test/")
  end

  # "/danbooru/test/unit/post_test.rb" => "test/unit/post_test.rb"
  # "/home/danbooru/bundle/gems/shoulda-context-2.0.0/lib/shoulda/context/context.rb" => nil
  def repo_path(file)
    path = Pathname.new(file.to_s).expand_path(Rails.root).relative_path_from(Rails.root).to_s
    path unless path.start_with?("..", "vendor/") || path.include?("/gems/")
  end

  def github_url(file, line)
    "https://github.com/#{@repo}/blob/#{@commit}/#{file}#L#{line}"
  end

  def title(result)
    "#{result.klass}: #{test_name(result)} (#{result.time.round(2)}s)"
  end

  # "test_: A post should work. " => "A post should work"
  def test_name(result)
    result.name.delete_prefix("test_:").strip.delete_suffix(".").upcase_first
  end

  # 22.5 => "22.50s", 559.04 => "9m 19s"
  def duration(seconds)
    if seconds < 60
      format("%.2fs", seconds)
    else
      "#{(seconds / 60).floor}m #{(seconds % 60).floor}s"
    end
  end

  # The share of the total test time, e.g. "87.4%".
  def percent(seconds)
    total = tests.sum(&:time)
    (total > 0) ? format("%.1f%%", 100 * seconds / total) : ""
  end

  def pluralize(count, string)
    "#{count} #{string.pluralize(count)}"
  end

  def escape_data(string)
    string.to_s.gsub(/[%\r\n]/, { "%" => "%25", "\r" => "%0D", "\n" => "%0A" })
  end

  # Annotation properties are separated by commas, and the message starts after `::`, so they need more escaping.
  def escape_property(string)
    escape_data(string).gsub(/[:,]/, { ":" => "%3A", "," => "%2C" })
  end
end
