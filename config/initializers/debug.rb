# frozen_string_literal: true

# Load the debugger in development and tests, so `binding.break` works and `bin/rdbg -A` can attach to the server. In
# production, it's not loaded unless you use `RUBYOPT=-rdebug`.
require "debug" if Rails.env.local?

# When a process forks, the debug gem keeps the debugger attached to both the parent and the child by default. This
# leaks a file and an at_exit handler in the parent on every fork, and ExternalCommand forks once per command, so keep
# the debugger attached to the parent only. Set RUBY_DEBUG_FORK_MODE to override this.
#
# @see https://github.com/ruby/debug#configuration
DEBUGGER__::CONFIG[:fork_mode] = :parent if defined?(DEBUGGER__::CONFIG) && ENV["RUBY_DEBUG_FORK_MODE"].blank?
