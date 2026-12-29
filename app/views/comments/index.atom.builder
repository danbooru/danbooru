atom_feed(root_url: comments_url) do |feed|
  title = "Comments"
  title += " by #{params[:search][:creator_name]}" if params.dig(:search, :creator_name).present?
  title += " on #{params[:search][:post_tags_match]}" if params.dig(:search, :post_tags_match).present?
  title += " on post ##{params[:search][:post_id]}" if params.dig(:search, :post_id).present?

  feed.title(title)
  feed.updated(@comments.first.try(:updated_at))
  dtext_references = DText.preprocess(@comments.map(&:body))

  @comments.each do |comment|
    feed.entry(comment, published: comment.created_at, updated: comment.updated_at) do |entry|
      entry.title("@#{comment.creator.name} on post ##{comment.post_id} (#{comment.post.presenter.humanized_essential_tag_string(tags_by_name: @tags_by_name)})")

      body = format_text(comment.body, media_embeds: true, references: dtext_references, base_url: root_url.chomp("/"))

      if comment.post.has_preview?
        entry.content(<<~EOS, type: "html")
          <img src="#{comment.post.media_asset.variant("360x360").file_url}"/>

          #{body}
        EOS
      else
        entry.content(body, type: "html")
      end

      entry.author do |author|
        author.name(comment.creator.name)
        author.uri(user_url(comment.creator))
      end
    end
  end
end
