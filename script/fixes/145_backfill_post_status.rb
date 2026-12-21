#!/usr/bin/env ruby

# Backfill posts.status from the is_pending, is_flagged, and is_deleted flags and pending appeals. Updates posts in
# batches by ID, and only updates posts whose status is wrong, so it's safe to rerun.
#
# Usage: script/fixes/145_backfill_post_status.rb (dry run), or FIX=true script/fixes/145_backfill_post_status.rb
# Set MIN_ID and MAX_ID to only backfill posts in that ID range (inclusive), and SLEEP to the number of seconds to wait
# between batches.

require_relative "base"

ActiveRecord::Base.logger = nil
fix = ENV.fetch("FIX", "false").truthy?
batch_size = Integer(ENV.fetch("BATCH_SIZE", "1000"))
sleep_time = Float(ENV.fetch("SLEEP", "5"))
min_id = Integer(ENV.fetch("MIN_ID", "0"))
max_id = Integer(ENV.fetch("MAX_ID") { Post.maximum(:id).to_i })

# Must match the statuses set by Post.new_from_upload, Post#delete!, PostApproval, PostFlag, and PostAppeal.
# 0 = active, 1 = pending, 2 = flagged, 3 = appealed, 4 = deleted.
new_status = Arel.sql(<<~SQL.squish)
  CASE
    WHEN posts.is_pending THEN 1
    WHEN posts.is_deleted AND EXISTS (SELECT 1 FROM post_appeals WHERE post_appeals.post_id = posts.id AND post_appeals.status = 0) THEN 3
    WHEN posts.is_deleted THEN 4
    WHEN posts.is_flagged THEN 2
    ELSE 0
  END
SQL

changes = Hash.new(0)
conflicting_flags = 0

(min_id..max_id).step(batch_size) do |start_id|
  batch = Post.where(id: start_id..[start_id + batch_size - 1, max_id].min)
  wrong = batch.where("posts.status != #{new_status}")

  wrong.group(:status, new_status).count.each do |(old, new), count|
    changes[[old, Post.statuses.key(new)]] += count
  end
  conflicting_flags += batch.where("posts.is_pending::int + posts.is_flagged::int + posts.is_deleted::int > 1").count

  if fix
    wrong.update_all("status = #{new_status}")
    sleep(sleep_time)
  end

  puts({ id: start_id, max_id:, changes: changes.size }.to_json) if ((start_id - min_id) / batch_size) % 100 == 0
end

changes.each do |(old, new), count|
  puts({ from: old, to: new, count:, fixed: fix }.to_json)
end
puts({ conflicting_flags: }.to_json)
