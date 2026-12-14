# frozen_string_literal: true

# This covers all Gelbooru-based sites.
class Source::URL::Gelbooru < Source::URL
  site "Gelbooru", url: "https://gelbooru.com" do
    credential :user_id, default: Danbooru.config.gelbooru_user_id, help: %{Your Gelbooru user ID.}
    credential :api_key, default: Danbooru.config.gelbooru_api_key, help: %{Your Gelbooru API key. Go to https://gelbooru.com/index.php?page=account&s=options to find your API key.}
  end

  site "Rule34.xxx", url: "https://rule34.xxx" do
    credential :user_id, default: Danbooru.config.rule34_xxx_user_id, help: %{Your Rule34.xxx user ID.}
    credential :api_key, default: Danbooru.config.rule34_xxx_api_key, help: %{Your Rule34.xxx API key. Go to https://rule34.xxx/index.php?page=account&s=options to find your API key.}
  end

  site "Safebooru", url: "https://safebooru.org"
  site "TBIB", url: "https://tbib.org"

  attr_reader :post_id #: (Integer | String)?
  attr_reader :md5, :image_type, :full_image_url #: String?

  def self.match?(url)
    url.domain.in?(%w[gelbooru.com safebooru.org tbib.org rule34.xxx])
  end

  def parse
    case [domain, *path_segments]

    # https://gelbooru.com/index.php?page=post&s=view&id=7798045
    # https://www.gelbooru.com/index.php?page=post&s=view&id=7798045
    # https://safebooru.org/index.php?page=post&s=view&id=4196948
    # https://tbib.org/index.php?page=post&s=view&id=11509934
    # https://rule34.xxx/index.php?page=post&s=view&id=6961597
    in _, "index.php" if params[:page] == "post" && params[:s] == "view" && params[:id].to_s.match?(/\A\d+\z/)
      @post_id = params[:id].to_i

    # https://gelbooru.com/index.php?page=post&s=list&md5=99d9977d6c3aa185083a2da22bd8acfb
    # https://safebooru.org/index.php?page=post&s=list&md5=99d9977d6c3aa185083a2da22bd8acfb
    # https://tbib.org/index.php?page=post&s=list&md5=99d9977d6c3aa185083a2da22bd8acfb
    # https://rule34.xxx/index.php?page=post&s=list&md5=0a8fff70045826d2b39fcde4eed17584
    in _, "index.php" if params[:page] == "post" && params[:s] == "list" && params[:md5].to_s.match?(/\A\h{32}\z/)
      @md5 = params[:md5]

    # https://gelbooru.com/index.php?page=dapi&s=post&q=index&id=7798045&json=1
    # https://safebooru.org/index.php?page=dapi&s=post&q=index&id=4196948&json=1
    # https://tbib.org/index.php?page=dapi&s=post&q=index&id=11387341&json=1
    # https://rule34.xxx/index.php?page=dapi&s=post&q=index&id=6961597&json=1
    in _, "index.php" if params[:page] == "dapi" && params[:q] == "index" && params[:id].to_s.match?(/\A\d+\z/)
      @post_id = params[:id].to_i

    # https://gelbooru.com//images/ee/5c/ee5c9a69db9602c95debdb9b98fb3e3e.jpeg
    # https://video-cdn3.gelbooru.com/images/62/95/6295154d082f04009160261b90e7176e.mp4
    # https://img2.gelbooru.com//images/a9/64/a96478bbf9bc3f0584f2b5ddf56025fa.webm
    # https://simg3.gelbooru.com//samples/0b/3a/sample_0b3ae5e225072b8e391c827cb470d29c.jpg
    # https://gelbooru.com/thumbnails/08/06/thumbnail_08066c138e7e138a47489a0934c29156.jpg
    in _, ("images" | "samples" | "thumbnails") => image_type, /\A\h{2}\z/ => h1, /\A\h{2}\z/ => h2, /\A(?:sample_|thumbnail_)?(\h{32})\.\w+\z/i
      @md5 = $1
      @image_type = image_type
      @full_image_url = url.to_s if image_type == "images"

    # http://simg2.gelbooru.com//samples/619/sample_fe84fb3f86020e120f4b4712fcbd3abf.jpeg?755046
    # http://simg.gelbooru.com//images/2003/edd1d2b3881cf70c3acf540780507531.png
    # https://safebooru.org//images/4016/64779fbfc87020ed5fd94854fe973bc0.jpeg
    # https://safebooru.org//samples/4016/sample_64779fbfc87020ed5fd94854fe973bc0.jpg?4196692
    # https://safebooru.org/thumbnails/4016/thumbnail_64779fbfc87020ed5fd94854fe973bc0.jpg?4196692
    # https://us.rule34.xxx//images/6120/0a8fff70045826d2b39fcde4eed17584.jpeg?6961597
    # https://us.rule34.xxx/thumbnails/6120/thumbnail_0a8fff70045826d2b39fcde4eed17584.jpg?6961597
    #
    # https://api-cdn-mp4.rule34.xxx/images/4330/2f85040320f64c0e42128a8b8f6071ce.mp4
    # https://ny5webm.rule34.xxx//images/4653/3c63956b940d0ff565faa8c7555b4686.mp4?5303486
    # https://img.rule34.xxx//images/4977/7d76919c2f713c580f69fe129d2d1a44.jpeg?5668795
    #
    # http://img3.rule34.xxx/img/rule34//images/1180/76c6497b5138c4122710c2d05458e729a8d34f7b.png?1190815 # XXX unhandled subdir
    in _, ("images" | "samples" | "thumbnails") => image_type, /\A\d+\z/ => directory, /\A(?:sample_|thumbnail_)?(\h{32})\.\w+\z/
      @md5 = $1
      @post_id = query if query&.match?(/\A\d+\z/)
      @image_type = image_type
      @full_image_url = url.to_s if image_type == "images"

    # Safebooru, TBIB, and old Rule34 image URLs use an unknown 40-byte hash.
    # https://safebooru.org//images/4016/d2f50befcdc304cbd9030f2d0832029f5fe8cccc.png
    # https://safebooru.org//samples/4016/sample_ffc6c5705d31422ddbaa7478deb560c985d2ee71.jpg?4196970
    # https://safebooru.org/thumbnails/4016/thumbnail_8d0664867c59acb3103bccd9a9a5562a193eadcd.jpg?4196980
    #
    # https://tbib.org//images/10754/afadcf830778bd1c9bf94899ace2c889d6bf2903.png
    # https://tbib.org//samples/10754/sample_afadcf830778bd1c9bf94899ace2c889d6bf2903.jpg?11509246
    # https://tbib.org/thumbnails/10754/thumbnail_afadcf830778bd1c9bf94899ace2c889d6bf2903.jpg?11509246
    #
    # http://rule34.xxx//images/993/5625625970c9ce8c5121fde518c2c4840801cd29.jpg?992983
    # http://aimg.rule34.xxx//samples/1267/sample_d628f215f27815dc9c1d365a199ee68e807efac1.jpg?1309664
    in ("safebooru.org" | "tbib.org" | "rule34.xxx"), ("images" | "samples" | "thumbnails") => image_type, /\A\d+\z/ => directory, /\A(?:sample_|thumbnail_)?(\h{40})\.\w+\z/
      @hash = $1
      @post_id = query if query&.match?(/\A\d+\z/)
      @image_type = image_type
      @full_image_url = url.to_s if image_type == "images"

    else
      nil
    end
  end

  def image_url?
    image_type.present?
  end

  def page_url
    if post_id.present?
      "https://#{domain}/index.php?page=post&s=view&id=#{post_id}"
    elsif md5.present?
      "https://#{domain}/index.php?page=post&s=list&md5=#{md5}"
    end
  end

  def api_url #: String?
    # https://gelbooru.com//index.php?page=dapi&s=post&q=index&tags=id:7903922
    # https://safebooru.org/index.php?page=dapi&s=post&q=index&tags=id:4197087
    # https://tbib.org/index.php?page=dapi&s=post&q=index&tags=id:11509246
    # https://api.rule34.xxx/index.php?page=post&s=view&id=6961597
    if post_id.present?
      # "https://#{domain}/index.php?page=dapi&s=post&q=index&id=#{post_id}&json=1"
      "https://#{domain}/index.php?page=dapi&s=post&q=index&tags=id:#{post_id}"
    # https://gelbooru.com//index.php?page=dapi&s=post&q=index&tags=md5:338078144fe77c9e5f35dbb585e749ec
    # https://safebooru.org/index.php?page=dapi&s=post&q=index&tags=md5:8c1fe66ff46d03725caa30135ad70e7e
    # https://tbib.org/index.php?page=dapi&s=post&q=index&tags=md5:8c1fe66ff46d03725caa30135ad70e7e
    # https://api.rule34.xxx//index.php?page=dapi&s=post&q=index&tags=md5:0a8fff70045826d2b39fcde4eed17584
    elsif md5.present?
      "https://#{domain}/index.php?page=dapi&s=post&q=index&tags=md5:#{md5}"
    end
  end
end
