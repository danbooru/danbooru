# frozen_string_literal: true

# @see Source::Extractor::Reddit
class Source::Extractor::RedditComment < Source::Extractor::Reddit
  def image_urls
    return super if parsed_url.image_url?

    # { "fydw0gk5ovai1": { "e": "AnimatedImage", "s": { "gif": "https://i.redd.it/fydw0gk5ovai1.gif", "mp4": "..." } } }
    # XXX Giphy GIFs and custom emotes aren't supported. They're not uploaded to Reddit, so they don't have a full image URL.
    comment["media_metadata"].to_h.filter_map do |_, media|
      Source::URL.parse(media.dig("s", "u") || media.dig("s", "gif")).try(:full_image_url)
    end
  end

  def page_url
    parsed_url.page_url || parsed_referer&.page_url
  end

  def tags
    []
  end

  def artist_commentary_title
  end

  def html_artist_commentary_desc
    CGI.unescapeHTML(comment["body_html"].to_s)
  end

  def dtext_artist_commentary_desc
    DText.from_html(html_artist_commentary_desc, base_url: "https://www.reddit.com") do |element|
      case element.name
      in "a"
        # Remove embedded images (if they appear in image_urls)
        if element[:href] && image_urls.include?(Source::URL.parse(element[:href]).try(:full_image_url))
          element.content = ""
        end
      in "span"
        # Transform spoiler tags
        if element.classes.include?("md-spoiler-text")
          element.name = "inline-spoiler"
        end
      else
        nil
      end
    end
  end

  def username
    comment["author"] unless comment["author"] == "[deleted]"
  end

  def comment_id #: String?
    parsed_url.comment_id || parsed_referer&.comment_id
  end

  # Request the comment itself, because large threads don't include every comment.
  def api_url #: String?
    "https://www.reddit.com/comments/#{work_id}.json?comment=#{comment_id}" if work_id.present? && comment_id.present?
  end

  memoize def comment
    find_comment(comment_id).to_h
  end
end
