# frozen_string_literal: true

# Note.com is a Japanese blog site that supports both on-site blogs like https://note.com/koma_labo and custom domains
# like https://sanriotimes.sanrio.co.jp.
#
# For custom domains we detect that the site is using Note in Source::Extractor::Null and instantiate
# Source::URL::Note directly. In this case we bypass the `match?` method, so we have to be careful to handle
# custom domains in `parse`, `page_url`, and `profile_url`.
#
# @see https://note.com/topic/noteprolist (list of custom domains)
# @see Source::Extractor::Note
class Source::URL::Note < Source::URL
  site "Note", url: "https://note.com", domains: %w[note.com note.mu st-note.com cloudfront.net amazonaws.com]

  RESERVED_USERNAMES = %w[api hashtag intent login magazine n search signup terms topic users]

  attr_reader :username, :post_id, :full_image_url #: String?

  def self.match?(url)
    url.domain.in?(%w[note.com note.mu st-note.com]) || url.host.in?(%w[d291vdycu0ht11.cloudfront.net d2l930y2yx77uc.cloudfront.net note-cakes-web-dev.s3.amazonaws.com])
  end

  def parse
    case [subdomain, domain, *path_segments]

    # https://assets.st-note.com/img/1623726537463-B8LOZ1JZUS.png?width=2000&height=2000&fit=bounds&format=jpg&quality=85 (sample)
    # https://assets.st-note.com/img/1623726537463-B8LOZ1JZUS.png (full resolution, but not the original file; potentially recompressed or transcoded to .webp)
    # https://d2l930y2yx77uc.cloudfront.net/img/1623726537463-B8LOZ1JZUS.png (original file)
    # https://note-cakes-web-dev.s3.amazonaws.com/img/1623726537463-B8LOZ1JZUS.png (original file)
    in _, _, "img", file if image_url?
      @full_image_url = "https://d2l930y2yx77uc.cloudfront.net/img/#{file}"

    # https://assets.st-note.com/production/uploads/images/14533920/profile_812af2baf1a6eb05c62182d43b0cbdbe.png?width=60 (profile picture)
    # https://assets.st-note.com/production/uploads/images/14533920/812af2baf1a6eb05c62182d43b0cbdbe.png (full resolution, but not original file)
    # https://assets.st-note.com/production/uploads/images/17105324/square_middle_c647f6629bcfe2638e23924d96a7aae4.jpeg?fit=bounds&format=jpeg&quality=45&width=112 (thumbnail)
    # https://assets.st-note.com/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg (full resolution, but not original file)
    # https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg (original file)
    # https://note-cakes-web-dev.s3.amazonaws.com/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg (original file)
    in _, _, "production", "uploads", "images", image_id, /\h\.\w+\z/ if image_url?
      @full_image_url = "https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/#{image_id}/#{filename[/\h+$/]}.#{file_ext}"

    # https://note.com/koma_labo/n/n32fb90fac512
    # https://note.mu/koma_labo/n/n32fb90fac512
    in _, ("note.com" | "note.mu"), username, "n", /^n\h{12}$/ => post_id
      @username = username
      @post_id = post_id

    # https://note.com/koma_labo
    # https://note.com/schizo_emu/m/m4d6814cea4e3
    # https://note.mu/schizo_emu/m/m4d6814cea4e3
    in _, ("note.com" | "note.mu"), username, *rest unless username.downcase.in?(RESERVED_USERNAMES)
      @username = username

    # https://biz.note.com/n/n45e0b603c87e
    # https://note.finetoday.com/n/n419c467ac34e
    # https://spodge.sports-f.co.jp/n/n7413cfd77176
    # https://ur-toshikikou-gov.note.jp/n/nc13367bbd73c
    in _, _, "n", /^n\h{12}$/ => post_id
      @post_id = post_id

    # https://d291vdycu0ht11.cloudfront.net/nuxt/production/img/ebc825f.png
    else
      nil
    end
  end

  def page_url
    if username.present? && post_id.present?
      "https://note.com/#{username}/n/#{post_id}"
    elsif post_id.present? && main_site?
      "https://note.com/n/#{post_id}"
    elsif post_id.present?
      "https://#{host}/n/#{post_id}"
    end
  end

  def profile_url
    if username.present?
      "https://note.com/#{username}"
    # https://biz.note.com/n/n45e0b603c87e -> https://biz.note.com
    elsif post_id.present? && !main_site?
      "https://#{host}"
    end
  end

  def main_site? #: bool
    host.in?(%w[note.com www.note.com note.mu www.note.mu])
  end
end
