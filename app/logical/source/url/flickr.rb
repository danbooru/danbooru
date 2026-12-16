# frozen_string_literal: true

class Source::URL::Flickr < Source::URL
  site "Flickr", url: "https://www.flickr.com", domains: %w[flickr.com staticflickr.com]

  attr_reader :username, :photo_id #: String?

  def self.match?(url)
    url.domain.in?(%w[flickr.com staticflickr.com])
  end

  def parse
    case [subdomain, domain, *path_segments]
    # https://www.flickr.com/photos/shirasaki408/49398982266/
    in _, "flickr.com", "photos", /\A[\w@-]+\z/ => username, /\A\d+\z/ => photo_id, *_rest unless username.downcase.in?(%w[organize tags upload])
      @username = username
      @photo_id = photo_id

    # https://www.flickr.com/people/shirasaki408/
    # https://www.flickr.com/photos/shirasaki408/
    # https://www.flickr.com/photos/shirasaki408/albums
    # https://www.flickr.com/photos/hizna/sets/72157629448846789/
    in _, "flickr.com", ("people" | "photos"), username, *_rest unless username.downcase.in?(%w[organize tags upload])
      @username = username
    else
      nil
    end
  end

  def page_url
    "https://www.flickr.com/photos/#{username}/#{photo_id}" if username.present? && photo_id.present?
  end

  def profile_url
    "https://www.flickr.com/people/#{username}" if username.present?
  end
end
