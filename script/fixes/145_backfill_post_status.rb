#!/usr/bin/env ruby

# Backfill posts.status from the is_pending, is_flagged, and is_deleted flags and pending appeals. Posts are
# active by default, so only the other statuses are set, after setting posts with no flags back to active. Later passes
# override earlier ones, so pending beats appealed, appealed beats deleted, and deleted beats flagged.
#
# The status index is dropped while the script runs and rebuilt at the end, so the updates don't have to add an entry to
# every index on posts. Nothing reads the status yet. If the script stops partway, rerun it.
#
# Usage: script/fixes/145_backfill_post_status.rb (dry run), or FIX=true script/fixes/145_backfill_post_status.rb
# Set BATCH_SIZE to the number of post IDs to update at once.

require_relative "base"

ActiveRecord::Base.logger = nil
fix = ENV.fetch("FIX", "false").truthy?
batch_size = Integer(ENV.fetch("BATCH_SIZE", "10000"))
connection = Post.connection
connection.execute("SET statement_timeout = 0")

def update_status(posts, status, fix)
  posts = posts.where.not(status: status)
  fix ? posts.update_all(status: Post.statuses.fetch(status)) : posts.count # rubocop:disable Rails/SkipsModelValidations
end

# This uses the status index to find only the posts that aren't active, so it runs before the index is dropped.
active_posts = Post.where(is_pending: false, is_flagged: false, is_deleted: false)
counts = { active: update_status(active_posts, :active, fix), deleted: 0 }

if fix
  connection.remove_index(:posts, name: :index_posts_on_status, algorithm: :concurrently, if_exists: true)
  puts({ dropped_index: :index_posts_on_status }.to_json)
end

counts[:flagged] = update_status(Post.flagged, :flagged, fix)

# Update deleted posts by ID range, because finding each batch with `in_batches` reads the table out of order, which is
# much slower.
max_id = Post.maximum(:id).to_i
(0..max_id).step(batch_size) do |start_id|
  deleted_posts = Post.deleted.where(id: start_id...(start_id + batch_size))
  counts[:deleted] += update_status(deleted_posts, :deleted, fix)
  puts({ id: start_id, max_id:, deleted: counts[:deleted] }.to_json) if (start_id / batch_size) % 100 == 0
end

counts[:appealed] = update_status(Post.deleted.appealed, :appealed, fix)
counts[:pending] = update_status(Post.pending, :pending, fix)

puts({ **counts, fixed: fix }.to_json)

if fix
  connection.add_index(:posts, :status, where: "status != 0", algorithm: :concurrently)
  puts({ rebuilt_index: :index_posts_on_status }.to_json)
end
