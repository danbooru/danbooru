#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "base"

fix = ENV.fetch("FIX", "false").truthy?
cond = ENV.fetch("COND", "true")

ForumPost.where(cond).where("body ~* ?", "forum #[0-9]+|/forum_posts/[0-9]+|topic #[0-9]+|/forum_topics/[0-9]+").find_each do |forum_post|
  begin
    expected_post_targets = forum_post.dtext_body.linked_forum_post_ids.map(&:to_s)
    expected_topic_targets = forum_post.dtext_body.linked_forum_topic_ids.map(&:to_s)
  rescue DText::Error => e
    puts({ id: forum_post.id, error: e.message })
    next
  end

  existing_post_targets = forum_post.dtext_links.forum_post_link.pluck(:link_target)
  existing_topic_targets = forum_post.dtext_links.forum_topic_link.pluck(:link_target)

  next if expected_post_targets.to_set == existing_post_targets.to_set &&
    expected_topic_targets.to_set == existing_topic_targets.to_set

  puts({
    id: forum_post.id,
    existing_posts: existing_post_targets,
    expected_posts: expected_post_targets,
    existing_topics: existing_topic_targets,
    expected_topics: expected_topic_targets,
  })

  if fix
    forum_post.transaction do
      if expected_post_targets.to_set != existing_post_targets.to_set
        forum_post.dtext_links.forum_post_link.delete_all
        expected_post_targets.each do |target|
          forum_post.dtext_links.create!(link_type: :forum_post_link, link_target: target)
        end
      end

      if expected_topic_targets.to_set != existing_topic_targets.to_set
        forum_post.dtext_links.forum_topic_link.delete_all
        expected_topic_targets.each do |target|
          forum_post.dtext_links.create!(link_type: :forum_topic_link, link_target: target)
        end
      end
    end
  end
end
