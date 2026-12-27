# frozen_string_literal: true

# The artist info shown on artist pages and artist searches.
class ArtistSummaryComponent < ApplicationComponent
  attr_reader :artist, :current_user

  delegate :wiki_page, to: :artist

  # @rbs artist: Artist
  # @rbs current_user: User
  # @rbs return: void
  def initialize(artist:, current_user:)
    super
    @artist = artist
    @current_user = current_user
  end

  #: (ArtistURL url) -> String?
  def url_class(url)
    if !url.is_active?
      "inactive-artist-url underline decoration-dotted"
    end
  end
end
