# frozen_string_literal: true

# Unhandled:
#
# https://scontent-lga3-1.cdninstagram.com/v/t51.2885-15/sh0.08/e35/s640x640/202831473_394388808595845_6890631933098833028_n.jpg?_nc_ht=scontent-lga3-1.cdninstagram.com&_nc_cat=109&_nc_ohc=Fcle68OyC80AX8VTGxs&edm=AABBvjUBAAAA&ccb=7-4&oh=00_AT_DYX0zhyNR9vo6ZFKfXjzEWqwFLLfEd3qcpAds5KIvnA&oe=6216DDB5&_nc_sid=83d603
# https://instagram.fgyn2-1.fna.fbcdn.net/v/t51.2885-15/260126945_125485689990401_3753783352853967169_n.webp?stp=dst-jpg_e35_s750x750_sh0.08&_nc_ht=instagram.fgyn2-1.fna.fbcdn.net&_nc_cat=105&_nc_ohc=7njl7WM7D1cAX_oe4xv&tn=ZvUMUWKqovKgvpX-&edm=AABBvjUBAAAA&ccb=7-4&ig_cache_key=Mjc2NTM3ODUzMDE2MTA4OTMyNw==.2-ccb7-4&oh=00_AT9T3WAiFaHEf1labFFZiXHjy-8nacOA13AWl6hDEPz_EQ&oe=6230B686&_nc_sid=83d603

class Source::URL::Instagram < Source::URL
  RESERVED_USERNAMES = %w[about accounts direct explore legal p reel reels s share stories tv uid]

  USERNAME_REGEX = /\A@?\w[\w.]*\z/ # itomugi, @the.name

  site "Instagram", url: "https://www.instagram.com", domains: %w[instagram.com instagr.am cdninstagram.com]

  attr_reader :username, :user_id, :work_id, :story_id, :highlight_id #: String?

  def self.match?(url)
    url.domain.in?(%w[instagram.com instagr.am cdninstagram.com]) || (url.domain == "fbcdn.net" && url.subdomain.to_s.include?("instagram"))
  end

  def parse
    case [subdomain, domain, *path_segments]

    # https://www.instagram.com/p/CbDW9mVuEnn/
    # https://www.instagram.com/reel/CV7mHEwgbeF/?utm_medium=copy_link
    # https://www.instagram.com/tv/CMjUD1epVWW/
    # https://www.instagram.com/reels/DdbSvdbNXaX/
    in _, "instagram.com", ("p" | "reel" | "reels" | "tv"), /\A[\w-]+\z/ => work_id
      @work_id = work_id

    # https://www.instagram.com/peachmomoko60/p/CyyRYaBxp25/
    in _, "instagram.com", username, ("p" | "reel" | "tv"), /\A[\w-]+\z/ => work_id unless username.delete_prefix("@").downcase.in?(RESERVED_USERNAMES)
      @work_id = work_id
      @username = username.delete_prefix("@") if username.match?(USERNAME_REGEX)

    # https://www.instagram.com/uid/25025320
    in _, "instagram.com", "uid", /\A\d+\z/ => user_id
      @user_id = user_id

    # https://www.instagram.com/stories/highlights/17895485201104054/
    in _, "instagram.com", "stories", "highlights", /\A\d+\z/ => highlight_id
      @highlight_id = highlight_id

    # https://www.instagram.com/stories/highlights/
    in _, "instagram.com", "stories", "highlights", *rest
      nil

    # https://www.instagram.com/stories/artgerm/4020743644683831577/
    in _, "instagram.com", "stories", USERNAME_REGEX => username, /\A\d+\z/ => story_id
      @username = username.delete_prefix("@")
      @story_id = story_id

    # https://www.instagram.com/stories/itomugi/
    in _, "instagram.com", "stories", USERNAME_REGEX => username, *rest
      @username = username.delete_prefix("@")

    # https://www.instagram.com/itomugi/
    # https://www.instagram.com/itomugi/tagged/
    in (nil | "www" | "m"), "instagram.com", USERNAME_REGEX => username, *rest unless username.delete_prefix("@").downcase.in?(RESERVED_USERNAMES)
      @username = username.delete_prefix("@")

    # https://instagr.am/p/CJVuiRZjrB9/
    in _, "instagr.am", "p", /\A[\w-]+\z/ => work_id
      @work_id = work_id

    # https://instagr.am/Zurasuta
    in _, "instagr.am", USERNAME_REGEX => username unless username.delete_prefix("@").downcase.in?(RESERVED_USERNAMES)
      @username = username.delete_prefix("@")

    else
      nil
    end
  end

  def image_url?
    domain.in?(%w[cdninstagram.com fbcdn.net])
  end

  def page_url
    if work_id.present?
      "https://www.instagram.com/p/#{work_id}/"
    elsif username.present? && story_id.present?
      "https://www.instagram.com/stories/#{username}/#{story_id}/"
    elsif highlight_id.present?
      "https://www.instagram.com/stories/highlights/#{highlight_id}/"
    end
  end

  def profile_url
    if username.present?
      # Instagram URLs canonically end with "/"
      "https://www.instagram.com/#{username}/"
    elsif user_id.present?
      "https://www.instagram.com/uid/#{user_id}"
    end
  end

  def secondary_url?
    profile_url? && username.blank?
  end
end
