# frozen_string_literal: true

# Danbooru::Tempdir.create is like `Dir.mktmpdir`, except if it's used without a block it automatically cleans up the
# directory when the object is garbage collected.
module Danbooru
  class Tempdir
    attr_reader :path

    def self.create(prefix_suffix = nil, &block)
      return new(prefix_suffix) unless block_given?

      tmpdir = new(prefix_suffix)
      yield tmpdir
    ensure
      tmpdir&.close
    end

    # @rbs prefix_suffix: untyped -- The prefix, or the prefix and suffix, of the directory name. See `Dir.mktmpdir`.
    def initialize(prefix_suffix = nil)
      @path = Dir.mktmpdir(prefix_suffix)
      ObjectSpace.define_finalizer(self, self.class.finalizer(@path))
    end

    def close
      FileUtils.rm_rf(path, secure: true)
      ObjectSpace.undefine_finalizer(self)
    end

    # Only delete the directory in the process that created it. Forked processes don't have the other threads that are
    # still using it, so they can garbage collect it while it's still in use.
    def self.finalizer(path, pid = Process.pid)
      proc do
        FileUtils.rm_rf(path, secure: true) if Process.pid == pid
      end
    end
  end
end
