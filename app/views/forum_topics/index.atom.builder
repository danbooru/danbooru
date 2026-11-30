atom_feed(root_url: forum_topics_url) do |feed|
  feed.title("Forum Topics")
  feed.updated(@forum_topics.first.try(:updated_at))
  dtext_references = DText.preprocess(@forum_topics.filter_map { it.original_post.body if it.original_post.present? && policy(it.original_post).show? })

  @forum_topics.each do |topic|
    feed.entry(topic, published: topic.created_at, updated: topic.updated_at) do |entry|
      entry.title("[#{topic.category}] #{topic.title}")
      entry.content(topic.original_post.dtext_body.format_text(references: dtext_references), type: "html") if topic.original_post.present? && policy(topic.original_post).show?

      entry.author do |author|
        author.name(topic.creator.name)
        author.uri(user_url(topic.creator_id))
      end
    end
  end
end
