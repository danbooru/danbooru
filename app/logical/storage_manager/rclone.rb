# frozen_string_literal: true

# A StorageManager that stores file on remote filesystem using rclone. Rclone
# can store files on most cloud storage systems. Requires the `rclone` binary to
# be installed and configured.
#
# @see https://rclone.org/
class StorageManager::Rclone < StorageManager
  class Error < StandardError; end
  attr_reader :remote, :bucket, :rclone_path, :rclone_options, :base_dir

  # @rbs remote: String -- The name of the rclone remote.
  # @rbs bucket: String -- The bucket to store files in.
  # @rbs base_dir: String? -- The directory in the bucket to store files in.
  # @rbs rclone_path: String -- The path to the rclone binary.
  # @rbs rclone_options: Hash[untyped, untyped] -- Extra options to pass to rclone.
  # @rbs **options: untyped -- Options to pass to StorageManager.
  def initialize(remote:, bucket:, base_dir: nil, rclone_path: "rclone", rclone_options: {}, **options)
    @remote = remote
    @bucket = bucket
    @base_dir = base_dir.to_s
    @rclone_path = rclone_path
    @rclone_options = rclone_options
    super(**options)
  end

  def store(file, path)
    rclone "copyto", file.path, key(path)
  end

  def delete(path)
    rclone "delete", key(path)
  end

  def open(path)
    file = Danbooru::Tempfile.new(binmode: true)
    local_path = file.path #: String
    rclone "copyto", key(path), local_path
    file.reopen(local_path, "rb")
    file
  rescue StandardError
    file&.close
    raise
  end

  def rclone(*args)
    success = system(rclone_path, *rclone_options, *args)
    raise Error, "rclone #{args.join(" ")}: #{$?}" if !success
  end

  def key(path)
    ":#{remote}:#{bucket}#{full_path(path)}"
  end

  def full_path(path)
    File.join(base_dir, path)
  end
end
