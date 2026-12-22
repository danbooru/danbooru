# frozen_string_literal: true

class Source::URL::Duitang < Source::URL
  site "Duitang", url: "https://www.duitang.com"

  attr_reader :blog_id, :user_id, :album_id, :full_image_url #: String?

  def self.match?(url)
    url.domain.in?(%w[duitang.com dtstatic.com])
  end

  def parse
    case [subdomain, domain, *path_segments]

    # https://c-ssl.dtstatic.com/uploads/item/201812/02/20181202220613_cqgwb.jpg
    # https://a-ssl.dtstatic.com/uploads/blog/202201/10/20220110201344_a992a.jpg
    # https://c-ssl.dtstatic.com/uploads/item/201812/02/20181202220613_cqgwb.thumb.400_0.jpg
    # https://c-ssl.dtstatic.com/uploads/avatar/202012/15/20201215234506_75e25.thumb.200_200_c.jpg
    # https://a-ho-img.dtstatic.com/uploads/item/201812/02/20181202220613_cqgwb.jpg
    in _, ("dtstatic.com" | "duitang.com"), "uploads", ("item" | "blog" | "avatar") => type, /\A\d+\z/ => month, /\A\d+\z/ => day, /\A\w+\./ => file
      # The old image hosts (c-ssl.dtstatic.com, img4.duitang.com) are dead.
      @full_image_url = "https://a-ho-img.dtstatic.com/uploads/#{type}/#{month}/#{day}/#{file.sub(/\.thumb\.\w+(?=\.\w+\z)/, "")}"

    # https://www.duitang.com/blog/?id=1026135391
    in _, "duitang.com", "blog", *_rest
      @blog_id = params[:id] if params[:id].to_s.match?(/\A\d+\z/)

    # https://www.duitang.com/people/?id=9044306
    in _, "duitang.com", "people", *_rest
      @user_id = params[:id] if params[:id].to_s.match?(/\A\d+\z/)

    # https://www.duitang.com/album/?id=81953329
    in _, "duitang.com", "album", *_rest
      @album_id = params[:id] if params[:id].to_s.match?(/\A\d+\z/)

    else
      nil
    end
  end

  def image_url?
    domain == "dtstatic.com" || full_image_url.present?
  end

  def image_sample?
    image_url? && basename.to_s.include?(".thumb.")
  end

  def page_url
    "https://www.duitang.com/blog/?id=#{blog_id}" if blog_id.present?
  end

  def profile_url
    "https://www.duitang.com/people/?id=#{user_id}" if user_id.present?
  end
end
