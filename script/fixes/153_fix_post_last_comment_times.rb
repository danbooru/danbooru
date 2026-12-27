#!/usr/bin/env ruby
# frozen_string_literal: true

# Recalculate the last comment and last bump times of posts where they're wrong, because of deleted or undeleted comments
# or the old 40 comment bump limit.
#
# Usage: script/fixes/153_fix_post_last_comment_times.rb (dry run), or FIX=true script/fixes/153_fix_post_last_comment_times.rb

require_relative "base"

ActiveRecord::Base.logger = nil
fix = ENV.fetch("FIX", "false").truthy?
Post.connection.execute("SET statement_timeout = 0")

wrong_posts = Post.joins(<<~SQL.squish).where(<<~SQL.squish)
  LEFT JOIN (
    SELECT
      post_id,
      MAX(created_at) AS last_commented_at,
      MAX(created_at) FILTER (WHERE NOT do_not_bump_post) AS last_comment_bumped_at
    FROM comments
    WHERE NOT is_deleted
    GROUP BY post_id
  ) AS correct ON correct.post_id = posts.id
SQL
  posts.last_commented_at IS DISTINCT FROM correct.last_commented_at
  OR posts.last_comment_bumped_at IS DISTINCT FROM correct.last_comment_bumped_at
SQL

post_ids = wrong_posts.order(:id).pluck(:id)

post_ids.each do |post_id|
  post = Post.find(post_id)
  old_times = post.slice(:last_commented_at, :last_comment_bumped_at)

  if fix
    Post.transaction { Comment.new(post: post).update_last_commented_at }
    puts({ id: post_id, old: old_times, new: post.reload.slice(:last_commented_at, :last_comment_bumped_at) }.to_json)
  else
    puts({ id: post_id, old: old_times }.to_json)
  end
end

puts({ wrong_posts: post_ids.size, fixed: fix }.to_json)
