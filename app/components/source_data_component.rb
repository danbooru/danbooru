# frozen_string_literal: true

class SourceDataComponent < ApplicationComponent
  attr_reader :source

  delegate :spinner_icon, :external_site_icon, to: :helpers

  #: (source: Source::Extractor?) -> void
  def initialize(source:)
    super
    @source = source
  end

  # Preload each artist's URLs and tag to avoid N+1 queries. Some extractors return an Array instead of a Relation, so we
  # can't call `includes` here.
  def artists
    @artists ||= source.artists.to_a.tap { ActiveRecord::Associations::Preloader.new(records: it, associations: [:urls, :tag]).call }
  end

  # The defaults for the new artist page. These are passed in the link so the page doesn't have to fetch the source again.
  def new_artist_params
    artist = source.new_artist
    { name: artist.name, other_names_string: artist.other_names_string, url_string: artist.url_string }
  end

  def profile_urls(artist)
    artist.sorted_urls.select(&:is_active?).reject(&:secondary_url?)
  end
end
