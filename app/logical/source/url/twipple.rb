# frozen_string_literal: true

class Source::URL::Twipple < Source::URL
  site "Twipple", url: "https://twpf.jp", domains: %w[twpl.jp twipple.jp twpf.jp]

  attr_reader :work_id, :username #: String?

  def self.match?(url)
    url.domain.in?(%w[twpl.jp twipple.jp twpf.jp])
  end

  def parse
    case [subdomain, domain, *path_segments]
    # http://p.twpl.jp/show/orig/DTaCZ
    # http://p.twipple.jp/show/orig/vXqaU
    in _, ("twpl.jp" | "twipple.jp"), "show", ("large" | "orig"), work_id
      @work_id = work_id

    # https://twpf.jp/swacoro
    # http://twpl.jp/swacoro
    in nil, ("twpl.jp" | "twpf.jp"), username
      @username = username

    else
      nil
    end
  end

  def page_url
    "http://p.twipple.jp/#{work_id}" if work_id.present?
  end

  def profile_url
    "https://twpf.jp/#{username}" if username.present?
  end
end
