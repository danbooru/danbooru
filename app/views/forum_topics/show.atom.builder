atom_feed(root_url: forum_topic_url(@forum_topic)) do |feed|
  feed.title(@forum_topic.title)
  feed.updated(@forum_topic.try(:updated_at))
  dtext_references = DText.preprocess(@forum_posts.map(&:body))

  @forum_posts.each do |post|
    feed.entry(post, published: post.created_at, updated: post.updated_at) do |entry|
      entry.title("@#{post.creator.name}: #{post.dtext_body.excerpt(length: 50, separator: /[[:space:]]/)}")
      entry.content(format_text(post.body, media_embeds: true, references: dtext_references, base_url: root_url.chomp("/")), type: "html")

      entry.author do |author|
        author.name(post.creator.name)
        author.uri(user_url(post.creator))
      end
    end
  end
end
