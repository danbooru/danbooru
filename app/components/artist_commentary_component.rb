# frozen_string_literal: true

# The artist's commentary box on the post page, with tabs to switch between the original and translated commentary.
class ArtistCommentaryComponent < ApplicationComponent
  attr_reader :artist_commentary

  delegate :original_present?, :translated_present?, to: :artist_commentary

  # @param artist_commentary [ArtistCommentary, nil] the post's commentary, if it has one.
  def initialize(artist_commentary:)
    super
    @artist_commentary = artist_commentary
  end

  def render?
    artist_commentary.present? && artist_commentary.any_field_present?
  end
end
