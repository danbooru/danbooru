# frozen_string_literal: true

# The tabs on the post index page for switching between the search results and an excerpt of the artist, wiki page, pool,
# or favorite group that was searched for. The search results are passed in as the component's content.
class PostSearchExcerptComponent < ApplicationComponent
  extend Memoist

  attr_reader :post_set, :current_user

  delegate :artist, :deleted_artist, :wiki_page, :deleted_wiki_page, :pool, :favgroup, to: :post_set
  delegate :link_to_wiki, :render_tag_change_notice, :wiki_page_other_names_list, to: :helpers

  # The controls on the right side of the tabs.
  renders_one :menu

  #: (post_set: PostSets::Post, current_user: User) -> void
  def initialize(post_set:, current_user:)
    super
    @post_set = post_set
    @current_user = current_user
  end

  memoize def excerpt_type #: Symbol?
    if hidden_artist?
      nil
    elsif artist.present?
      :artist
    elsif deleted_artist.present?
      :deleted_artist
    elsif post_set.tag&.artist?
      :missing_artist
    elsif wiki_page.present?
      :wiki_page
    elsif pool.present?
      :pool
    elsif favgroup.present?
      :favgroup
    elsif deleted_wiki_page.present?
      :deleted_wiki_page
    elsif post_set.has_blank_wiki?
      :missing_wiki_page
    end
  end

  # Show the excerpt first if the search didn't have any results.
  def open? #: bool
    excerpt_type.present? && post_set.posts.empty?
  end

  def excerpt_link
    case excerpt_type
    when :artist
      tab_link("Artist", artist_path(artist), classes: "artist-excerpt-link")
    when :deleted_artist
      tab_link("Artist", artist_path(deleted_artist), classes: "artist-excerpt-link")
    when :missing_artist
      tab_link("Artist", new_artist_path(artist: { name: post_set.tag.name }), classes: "artist-excerpt-link", rel: "nofollow")
    when :wiki_page
      tab_link("Wiki", wiki_page_path(wiki_page), classes: "wiki-excerpt-link")
    when :pool
      tab_link("Pool", pool_path(pool), classes: "pool-excerpt-link")
    when :favgroup
      tab_link("Favorite Group", favorite_group_path(favgroup), classes: "favgroup-excerpt-link")
    when :deleted_wiki_page
      tab_link("Wiki", wiki_page_path(deleted_wiki_page), classes: "wiki-excerpt-link")
    when :missing_wiki_page
      tab_link("Wiki", new_wiki_page_path(wiki_page: { title: post_set.tag.name }), classes: "blank-wiki-excerpt-link", rel: "nofollow")
    end
  end

  private

  # Banned artists are only shown to approvers.
  def hidden_artist? #: bool
    artist.present? && artist.is_banned? && !current_user.is_approver?
  end

  def tab_link(name, url, classes:, **options)
    link_to(name, url, "id": "show-excerpt-link", "class": class_names(classes, active: open?), "x-bind:class": "{ active: open }", "x-on:click": "showExcerpt($event)", **options)
  end
end
