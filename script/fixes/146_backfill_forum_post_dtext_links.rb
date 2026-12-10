#!/usr/bin/env ruby
# frozen_string_literal: true

require_relative "base"

fix = ENV.fetch("FIX", "false").truthy?
# Applies to forum posts, wiki pages, and pools, so only use columns all three have, e.g. COND="id > 1000".
cond = ENV.fetch("COND", "true")

pattern = "forum #[0-9]+|/forum_posts/[0-9]+|topic #[0-9]+|/forum_topics/[0-9]+"
relations = {
  ForumPost.where(cond).where("body ~* ?", pattern) => :dtext_body.to_proc,
  WikiPage.where(cond).where("body ~* ?", pattern) => :dtext_body.to_proc,
  Pool.where(cond).where("description ~* ?", pattern) => :dtext_description.to_proc,
}

relations.each do |relation, dtext_for|
  relation.find_each do |record|
    begin
      dtext = dtext_for.call(record)
      expected_post_targets = dtext.linked_forum_post_ids.map(&:to_s)
      expected_topic_targets = dtext.linked_forum_topic_ids.map(&:to_s)
    rescue DText::Error => e
      puts({ model: record.class.name, id: record.id, error: e.message })
      next
    end

    existing_post_targets = record.dtext_links.forum_post_link.pluck(:link_target)
    existing_topic_targets = record.dtext_links.forum_topic_link.pluck(:link_target)

    next if expected_post_targets.to_set == existing_post_targets.to_set &&
      expected_topic_targets.to_set == existing_topic_targets.to_set

    puts({
      model: record.class.name,
      id: record.id,
      existing_posts: existing_post_targets,
      expected_posts: expected_post_targets,
      existing_topics: existing_topic_targets,
      expected_topics: expected_topic_targets,
    })

    if fix
      record.transaction do
        if expected_post_targets.to_set != existing_post_targets.to_set
          record.dtext_links.forum_post_link.delete_all
          expected_post_targets.each do |target|
            record.dtext_links.create!(link_type: :forum_post_link, link_target: target)
          end
        end

        if expected_topic_targets.to_set != existing_topic_targets.to_set
          record.dtext_links.forum_topic_link.delete_all
          expected_topic_targets.each do |target|
            record.dtext_links.create!(link_type: :forum_topic_link, link_target: target)
          end
        end
      end
    end
  end
end
