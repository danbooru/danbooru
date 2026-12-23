module KnownBugHelper
  # Test a known bug. The test runs the block, skips while the block fails, and fails once it passes, so that whoever
  # fixes the bug knows to turn it into a normal test.
  #
  # When we don't know the right value for after the fix, assert that the value isn't the current wrong one, e.g.
  # `assert_not_equal("<wrong value>", value)`. For media files, check the pixel hash and preview that way, and use
  # `:known_bug` for the file in `should_have_pixel_hashes` and `should_generate_previews`. The test then fails whenever
  # any of them change, so whoever changes them can check whether the new values are right.
  #
  # @rbs name: String -- what the test should do once the bug is fixed, ending with the issue, e.g. "parse
  #   QuickTime MP4s as videos (#6967)"
  def should_when_fixed(name, &block)
    should name do
      error = begin
        instance_exec(&block)
        nil
      rescue Minitest::Assertion, StandardError => e
        e
      end

      if error.nil?
        flunk("this known bug's test passes now: if the bug is fixed and the new values are right, change " \
              "`should_when_fixed` to `should` and test the new values")
      end

      # Skip outside of the rescue block. Otherwise the error becomes the skip's cause, and parallel tests crash if it
      # can't be sent to the main process.
      skip("known bug: #{error.class}: #{error.message.to_s.lines.first}")
    end
  end
end
