#!/usr/bin/env ruby
# frozen_string_literal: true

# Rename the files listed by 149_list_media_asset_files_to_rename.rb, and leave symlinks at the old names so that old URLs
# keep working. Both names work the whole time. Run this on the image server, as the user that owns the files. It doesn't
# need Rails.
#
# Don't delete or regenerate files while this runs. To undo it, swap the paths in the list.
#
# With VERBOSE=true, it prints a shell command for each change it makes, in the order it makes them, so the output is a
# log of exactly what changed. Lines that aren't commands start with `#`.
#
# Usage: BASE_DIR=/srv/images FIX=true VERBOSE=true RATE=500 ruby 150_rename_media_asset_files.rb < full.tsv > rename.log

require "pathname" # rubocop:disable Lint/RedundantRequireStatement -- older Rubies need it
require "securerandom"
require "shellwords"

base_dir = ENV.fetch("BASE_DIR")
fix = ENV["FIX"] == "true"
rate = ENV.fetch("RATE", 0).to_f # The max number of files to rename per second, or 0 for no limit.
VERBOSE = ENV["VERBOSE"] == "true"

# Print a change as a shell command, after it's made.
def log(*command)
  puts command.shelljoin if VERBOSE
end

# Like `FileUtils.mkdir_p`, but logs each directory it creates.
def mkdir_p(dir)
  return if File.directory?(dir)

  mkdir_p(File.dirname(dir))
  Dir.mkdir(dir)
  log("mkdir", dir)
rescue Errno::EEXIST
  nil
end

def link(path, new_path)
  File.link(path, new_path)
  log("ln", path, new_path)
end

def symlink(target, path)
  File.symlink(target, path)
  log("ln", "-s", target, path)
end

def move(path, new_path)
  File.rename(path, new_path)
  log("mv", "-T", path, new_path)
end

def link_target(path, link_path)
  Pathname.new(path).relative_path_from(Pathname.new(link_path).dirname).to_s
end

# Never follows symlinks, unlike `File.identical?`. Otherwise a link to the file would look like a second copy of it.
def same_file?(stat, path)
  other = File.lstat(path)
  [stat.dev, stat.ino] == [other.dev, other.ino]
end

# Create a file under a temporary name, then move it into place.
def replace(path)
  temp_path = "#{path}-#{SecureRandom.uuid}.tmp"
  yield temp_path
  move(temp_path, path)
ensure
  if File.symlink?(temp_path) || File.exist?(temp_path)
    File.delete(temp_path)
    log("rm", temp_path)
  end
end

# @return [Symbol] What was done with the file.
def rename(old_path, new_path, fix:)
  return :conflict if old_path == new_path

  old_stat = File.lstat(old_path)
  if old_stat.symlink?
    return (File.readlink(old_path) == link_target(new_path, old_path) && File.file?(new_path)) ? :done : :broken_link
  end

  new_exists = File.exist?(new_path) || File.symlink?(new_path)
  new_is_link = File.symlink?(new_path) && File.readlink(new_path) == link_target(old_path, new_path)

  # If both names are different files, we can't tell which one is right.
  return :conflict if new_exists && !new_is_link && !same_file?(old_stat, new_path)
  return :not_renamed if !fix

  if new_is_link
    replace(new_path) { |temp_path| link(old_path, temp_path) }
  elsif !new_exists
    mkdir_p(File.dirname(new_path))
    link(old_path, new_path)
  end

  replace(old_path) { |temp_path| symlink(link_target(new_path, old_path), temp_path) }
  :renamed
rescue Errno::ENOENT
  :missing
rescue Errno::EEXIST
  :conflict
end

counts = Hash.new(0)
started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

$stdin.each_line(chomp: true) do |line|
  # /original/94/43/944364e77f56183e2ebd75de757488e2.jpg	/original/iu/Q/iuQRl7d7nX2b.jpg
  old_path, new_path = line.split("\t").map { |path| File.join(base_dir, path) }
  result = rename(old_path, new_path, fix: fix)
  counts[result] += 1
  puts "# #{result}\t#{line}" if %i[missing conflict broken_link].include?(result)

  total = counts.values.sum
  elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
  warn "#{counts} (#{(total / elapsed).round}/s)" if total % 100_000 == 0
  sleep([(counts[:renamed] / rate) - elapsed, 0].max) if rate > 0
end

warn "Finished: #{counts}"
warn "Dry run. Run with FIX=true to rename the files." if !fix
