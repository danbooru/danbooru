#!/usr/bin/env ruby

# Delete duplicate forum topic visits, so a unique index can be added on (user_id, forum_topic_id). For each user and
# topic, keep the visit with the latest last_read_at (the highest ID if tied) and delete the rest.
#
# Usage: script/fixes/145_dedupe_forum_topic_visits.rb (dry run), or FIX=true script/fixes/145_dedupe_forum_topic_visits.rb

require_relative "base"

ActiveRecord::Base.logger = nil
fix = ENV.fetch("FIX", "false").truthy?

duplicates = ForumTopicVisit.where(<<~SQL.squish)
  id IN (
    SELECT id FROM (
      SELECT id, row_number() OVER (PARTITION BY user_id, forum_topic_id ORDER BY last_read_at DESC, id DESC) AS rank
      FROM forum_topic_visits
    ) AS ranked_visits
    WHERE rank > 1
  )
SQL

duplicates.find_each do |visit|
  puts ({ id: visit.id, user_id: visit.user_id, forum_topic_id: visit.forum_topic_id, last_read_at: visit.last_read_at }).to_json
end

if fix
  puts ({ deleted: duplicates.delete_all }).to_json
end
