# frozen_string_literal: true

class NavbarComponent < ApplicationComponent
  attr_reader :current_user

  delegate :li_link_to, :unread_dmail_indicator, :close_icon, :menu_icon, :main_app, :image_pack_tag, :halloween?, :christmas?, to: :helpers

  #: (current_user: User) -> void
  def initialize(current_user:)
    super
    @current_user = current_user
  end

  def app_name
    if halloween? && Danbooru.config.app_name.include?("booru")
      Danbooru.config.app_name.gsub("booru", "-BOO-ru")
    elsif christmas? && Danbooru.config.app_name.include?("booru")
      Danbooru.config.app_name.gsub("booru", "b-HOHOHO-ru")
    else
      Danbooru.config.app_name
    end
  end

  def logo_filename
    if halloween?
      "halloween-logo-128x128.png"
    elsif christmas?
      "christmas-logo-128x128.png"
    else
      "danbooru-logo-128x128.png"
    end
  end

  def pending_report_count
    @pending_report_count ||= ModerationReport.pending.count
  end

  def pending_dmca_count
    @pending_dmca_count ||= DmcaRequest.pending.count
  end

  def nav_link_to(*args, **options, &block)
    klass = options.delete(:class)
    url = args.last

    if nav_link_match(url)
      klass = "#{klass} current font-bold"
    end

    li_link_to(*args, id_prefix: "nav-", class: klass, **options, &block)
  end

  def nav_link_match(url)
    url =~ case controller_name
    when "sessions", "users", "settings"
      %r{^/(session|users)}

    when "comments"
      %r{^/comments}

    when "notes", "note_versions"
      %r{^/notes}

    when "posts", "uploads", "post_versions", "favorites"
      %r{^/post}

    when "artists", "artist_versions"
      %r{^/artist}

    when "tags", "tag_aliases", "tag_implications"
      %r{^/tags}

    when "pools", "pool_versions"
      %r{^/pools}

    when "moderator_dashboard"
      %r{^/moderator}

    when "wiki_pages", "wiki_page_versions"
      %r{^/wiki_pages}

    when "forum_topics", "forum_posts"
      %r{^/forum_topics}

    else
      %r{^/static}
    end
  end
end
