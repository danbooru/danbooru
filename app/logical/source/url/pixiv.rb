# frozen_string_literal: true

module Source
  class URL::Pixiv < Source::URL
    site "Pixiv" do
      url "https://www.pixiv.net"
      domains %w[pximg.net pixiv.net pixiv.me pixiv.cc p.tl phixiv.net]

      credential :phpsessid, default: Danbooru.config.pixiv_phpsessid, help: %{Your Pixiv `PHPSESSID` cookie.}
    end

    extractors { [Source::Extractor::Pixiv, Source::Extractor::URLShortener] }

    attr_reader :work_id, :image_hash, :image_type, :username, :user_id, :novel_id, :novel_series_id #: String?
    attr_reader :novel_embedded_image_id, :redirect_url #: String?
    attr_reader :page, :ugoira_frame #: Integer?
    attr_reader :date #: Array[String | Integer]?

    def self.match?(url)
      url.domain.in?(%w[pximg.net pixiv.net pixiv.me pixiv.cc p.tl phixiv.net]) &&
        !Source::URL::Fanbox.match?(url) &&       # https://pixiv.net/fanbox/creator/1566167
        !Source::URL::PixivSketch.match?(url) &&  # https://sketch.pixiv.net/items/5835314698645024323
        !Source::URL::PixivComic.match?(url) &&   # https://comic.pixiv.net/works/10137
        !Source::URL::PixivFactory.match?(url) && # https://factory.pixiv.net/palette/collections/imys_tachie#image-13760863
        !Source::URL::Booth.match?(url)           # https://booth.pximg.net/b242a7bd-0747-48c4-891d-9e8552edd5d7/i/3746752/52dbee27-7ad2-4048-9c1d-827eee36625c.jpg
    end

    def parse
      case [subdomain, domain, *path_segments]
      # https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png
      # https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg
      # https://i.pximg.net/img-zip-ugoira/img/2016/04/09/14/25/29/56268141_ugoira1920x1080.zip
      # https://i.pximg.net/img-zip-ugoira/img/2026/03/20/14/30/40/142520613-15ca79b1a148b305fcc73d45564b51b2_ugoira600x600.zip
      # https://i.pximg.net/img-original/img/2019/05/27/17/59/33/74932152_ugoira0.jpg
      # https://i-f.pximg.net/img-original/img/2020/02/19/00/40/18/79584713_p0.png
      # http://i1.pixiv.net/img-inf/img/2011/05/01/23/28/04/18557054_64x64.jpg
      # http://i1.pixiv.net/img-inf/img/2011/05/01/23/28/04/18557054_s.png
      # https://i.pximg.net/custom-thumb/img/2022/03/08/00/00/56/96755248_p0_custom1200.jpg

      # https://i.pximg.net/c/ic0:900:1280/img-original/img/2024/04/26/13/03/41/118168794_p8.jpg
      # https://i.pximg.net/c/ic1280:900:2560/img-original/img/2024/04/26/13/03/41/118168794_p8.jpg
      # https://i.pximg.net/c/250x250_80_a2/img-master/img/2014/10/29/09/27/19/46785915_p0_square1200.jpg
      # https://i.pximg.net/c/360x360_70/custom-thumb/img/2022/03/08/00/00/56/96755248_p0_custom1200.jpg
      # https://i.pximg.net/c/240x240/img-master/img/2017/04/04/08/57/38/62247364_master1200.jpg
      # http://i1.pixiv.net/c/600x600/img-master/img/2014/10/02/13/51/23/46304396_p0_master1200.jpg

      # https://i.pximg.net/c/600x600/novel-cover-master/img/2022/10/23/17/33/05/ci18588585_2332b5586ce5a9b039859254b6b220d4_master1200.jpg (sample image; ci = cover image)
      # https://i.pximg.net/novel-cover-original/img/2022/10/23/17/33/05/ci18588585_2332b5586ce5a9b039859254b6b220d4.jpg (full image)
      # https://i.pximg.net/novel-cover-original/img/2018/04/02/19/38/29/9434677_6ab6c651d5568ff39e2ba6ab45edaf28.jpg (assumed novel cover image)
      # http://i1.pixiv.net/novel-cover-original/img/2016/11/11/20/11/46/7463785_0e2446dc1671dd3a4937dfaee39c227f.jpg

      # https://i.pximg.net/c/1200x1200/novel-cover-master/img/2022/11/02/10/04/22/tei62073304808_46e2ad585d3b76d042a1f12ea49625e5_master1200.jpg (sample image)
      # https://i.pximg.net/novel-cover-original/img/2022/11/02/10/04/22/tei62073304808_46e2ad585d3b76d042a1f12ea49625e5.jpg (full image; tei = text embedded image, image embedded in novel text)

      # https://i.pximg.net/c/480x960/novel-cover-master/img/2022/10/23/17/31/13/sci9593812_3eb12772f4715a9700d44ffee1107adc_master1200.jpg (sample image; sci = series cover image)
      # https://i.pximg.net/novel-cover-original/img/2022/10/23/17/31/13/sci9593812_3eb12772f4715a9700d44ffee1107adc.jpg (full image)
      #
      # https://i.pximg.net/c/250x250_80_a2/img-master/img/2026/03/01/07/35/25/141762848-757d4d64b92a41c496c04aa34ae56855_p0_square1200.jpg
      # https://i.pximg.net/img-original/img/2026/03/01/07/35/25/141762848-757d4d64b92a41c496c04aa34ae56855_p0.jpg
      in *, ("img-original" | "img-master" | "img-zip-ugoira" | "img-inf" | "custom-thumb" | "novel-cover-original" | "novel-cover-master") => image_type, "img", /\A\d{4}\z/ => year, /\A\d{2}\z/ => month, /\A\d{2}\z/ => day, /\A\d{2}\z/ => hour, /\A\d{2}\z/ => min, /\A\d{2}\z/ => sec, _ if image_url?
        @image_type = image_type
        @date = [year, month, day, hour, min, sec]
        parse_filename

      # http://img18.pixiv.net/img/evazion/14901720.png
      # http://i2.pixiv.net/img18/img/evazion/14901720.png
      # http://i2.pixiv.net/img18/img/evazion/14901720_m.png
      # http://i2.pixiv.net/img18/img/evazion/14901720_s.png
      # http://i1.pixiv.net/img07/img/pasirism/18557054_p1.png
      # http://i1.pixiv.net/img53/img/themare/39735353_big_p1.jpg
      # http://img25.pixiv.net/img/master4th/16024681
      in *, "img", username, file if image_url?
        parse_filename
        @username = username

      # https://i.pximg.net/user-profile/img/2014/12/18/10/31/23/8733472_7dc7310db6cc37163af145d04499e411_170.jpg
      in *, "user-profile", "img", /\A\d{4}\z/ => year, /\A\d{2}\z/ => month, /\A\d{2}\z/ => day, /\A\d{2}\z/ => hour, /\A\d{2}\z/ => min, /\A\d{2}\z/ => sec, _ if image_url?
        @date = [year, month, day, hour, min, sec]

      # https://i.pximg.net/background/img/2015/10/25/08/45/27/198128_77ddf78cdb162e3d1c0d5134af185813.jpg
      # https://i.pximg.net/c/1920x960_80_a2_g5/background/img/2024/11/08/13/57/28/16699330_6c8a2ddee87ea8584a83f51301552f62.jpg
      in *, "background", "img", /\A\d{4}\z/ => year, /\A\d{2}\z/ => month, /\A\d{2}\z/ => day, /\A\d{2}\z/ => hour, /\A\d{2}\z/ => min, /\A\d{2}\z/ => sec, _ if image_url?
        @image_type = "background"
        @date = [year, month, day, hour, min, sec]
        parse_filename

      # https://i.pximg.net/imgaz/upload/20240417/163474511.jpg
      # https://i.pximg.net/imgaz/upload/20240809/962537205.jpg
      # Probably contest images, like the URLs below.
      in _, _, "imgaz", "upload", /\A(\d{4})(\d{2})(\d{2})\z/, _ if image_url?
        @image_type = "imgaz"
        @date = [$1, $2, $3, 0, 0, 0]

      # https://i.pximg.net/imgaz/2022/11/17/21/27/54/contest_pc_header_ja_606.jpg
      # https://i.pximg.net/imgaz/2024/07/31/19/27/09/contest_ogp_813.png
      in _, _, "imgaz", /\A\d{4}\z/ => year, /\A\d{2}\z/ => month, /\A\d{2}\z/ => day, /\A\d{2}\z/ => hour, /\A\d{2}\z/ => min, /\A\d{2}\z/ => sec, _ if image_url?
        @image_type = "imgaz"
        @date = [year, month, day, hour, min, sec]

      # https://www.pixiv.net/en/artworks/46324488
      # https://www.pixiv.net/artworks/46324488
      in _, ("pixiv.net" | "phixiv.net"), *, "artworks", /\A\d+\z/ => work_id
        @work_id = work_id

      # https://www.pixiv.net/novel/show.php?id=9434677
      # http://www.pixiv.net/novel/show.php?id=235466&mode=cover
      in _, "pixiv.net", "novel", "show.php" if params[:id].to_s.match?(/\A\d+\z/)
        @novel_id = params[:id]

      # https://embed.pixiv.net/novel.php?id=18588585&mdate=20221102100423 (twitter embed image)
      in "embed", "pixiv.net", "novel.php" if params[:id].to_s.match?(/\A\d+\z/)
        @novel_id = params[:id]

      # https://www.pixiv.net/novel/series/9593812
      in _, "pixiv.net", "novel", "series", /^\d+$/ => novel_series_id
        @novel_series_id = novel_series_id

      # http://www.pixiv.net/i/18557054
      in _, "pixiv.net", "i", /\A\d+\z/ => work_id
        @work_id = work_id

      # http://www.pixiv.net/member_illust.php?mode=medium&illust_id=18557054
      # http://www.pixiv.net/member_illust.php?mode=big&illust_id=18557054
      # http://www.pixiv.net/member_illust.php?mode=manga&illust_id=18557054
      # http://www.pixiv.net/member_illust.php?mode=manga_big&illust_id=18557054&page=1
      in _, ("pixiv.net" | "phixiv.net"), "member_illust.php" if params[:illust_id].to_s.match?(/\A\d+\z/)
        @work_id = params[:illust_id]

      # https://www.pixiv.net/member_illust.php?id=39474427
      in _, "pixiv.net", "member_illust.php" if params[:id].to_s.match?(/\A\d+\z/)
        @user_id = params[:id]

      # https://www.pixiv.net/member.php?id=339253
      # http://www.pixiv.net/novel/member.php?id=76567
      in _, "pixiv.net", *, "member.php" if params[:id].to_s.match?(/\A\d+\z/)
        @user_id = params[:id]

      # https://www.pixiv.net/u/9202877
      # https://www.pixiv.net/users/9202877
      # https://www.pixiv.net/users/76567/novels
      # https://www.pixiv.net/users/39598149/illustrations?p=1
      # https://www.pixiv.net/user/13569921/series/81967
      in _, "pixiv.net", ("u" | "user" | "users"), /\A\d+\z/ => user_id, *rest
        @user_id = user_id

      # https://www.pixiv.net/en/users/9202877
      # https://www.pixiv.net/en/users/76567/novels
      in _, "pixiv.net", _, ("u" | "users"), /\A\d+\z/ => user_id, *rest
        @user_id = user_id

      # https://www.pixiv.net/stacc/noizave
      in _, "pixiv.net", "stacc", username
        @username = username

      # http://www.pixiv.me/noizave
      in _, "pixiv.me", username
        @username = username

      # https://pixiv.cc/zerousagi/
      in _, "pixiv.cc", username
        @username = username

      # http://p.tl/i/40009777
      in _, "p.tl", "i", /\A\d+\z/ => work_id
        @work_id = work_id

      # http://p.tl/m/755548
      in _, "p.tl", "m", /\A\d+\z/ => user_id
        @user_id = user_id

      # https://www.pixiv.net/jump.php?https%3A%2F%2Fwww.google.com
      in _, "pixiv.net", "jump.php"
        @redirect_url = query

      # http://p.tl/dcYB/ (dead; Pixiv's URL shortening service, closed in 2017)
      else
        nil
      end
    end

    def parse_filename #: void
      case filename&.split("_").to_a

      # https://i.pximg.net/c/250x250_80_a2/img-master/img/2026/03/01/07/35/25/141762848-757d4d64b92a41c496c04aa34ae56855_p0_square1200.jpg
      # https://i.pximg.net/img-original/img/2026/03/01/07/35/25/141762848-757d4d64b92a41c496c04aa34ae56855_p0.jpg
      in /^\d+-\h{32}$/ => id_hash, /^p\d+$/ => page, *rest
        @work_id, @image_hash = id_hash.split("-")
        @page = page.delete_prefix("p").to_i

      # https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png
      # https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg
      # http://i1.pixiv.net/img07/img/pasirism/18557054_p1.png
      in /^\d+$/ => work_id, /^p\d+$/ => page, *rest
        @work_id = work_id
        @page = page.delete_prefix("p").to_i

      # http://i1.pixiv.net/img53/img/themare/39735353_big_p1.jpg
      in /^\d+$/ => work_id, "big", /^p\d+$/ => page
        @work_id = work_id
        @page = page.delete_prefix("p").to_i

      # https://i.pximg.net/c/600x600/novel-cover-master/img/2022/10/23/17/33/05/ci18588585_2332b5586ce5a9b039859254b6b220d4_master1200.jpg (sample image; ci = cover image)
      # https://i.pximg.net/novel-cover-original/img/2022/10/23/17/33/05/ci18588585_2332b5586ce5a9b039859254b6b220d4.jpg (full image)
      # https://i.pximg.net/novel-cover-original/img/2018/04/02/19/38/29/9434677_6ab6c651d5568ff39e2ba6ab45edaf28.jpg (assumed novel cover image)
      in /^(ci)?\d+$/ => novel_id, /^\h{32}$/, *rest if image_type.in?(%w[novel-cover-original novel-cover-master])
        @novel_id = novel_id.delete_prefix("ci")

      # https://i.pximg.net/c/480x960/novel-cover-master/img/2022/10/23/17/31/13/sci9593812_3eb12772f4715a9700d44ffee1107adc_master1200.jpg (sample image; sci = series cover image)
      # https://i.pximg.net/novel-cover-original/img/2022/10/23/17/31/13/sci9593812_3eb12772f4715a9700d44ffee1107adc.jpg (full image)
      in /^sci\d+$/ => novel_series_id, /^\h{32}$/, *rest
        @novel_series_id = novel_series_id.delete_prefix("sci")

      # https://i.pximg.net/c/1200x1200/novel-cover-master/img/2022/11/02/10/04/22/tei62073304808_46e2ad585d3b76d042a1f12ea49625e5_master1200.jpg (sample image)
      # https://i.pximg.net/novel-cover-original/img/2022/11/02/10/04/22/tei62073304808_46e2ad585d3b76d042a1f12ea49625e5.jpg (full image; tei = text embedded image, image embedded in novel text)
      in /^tei\d+$/ => novel_embedded_image_id, /^\h{32}$/, *rest
        @novel_embedded_image_id = novel_embedded_image_id.delete_prefix("tei")

      # https://i.pximg.net/background/img/2024/11/08/13/57/28/16699330_6c8a2ddee87ea8584a83f51301552f62.jpg
      in /^\d+$/ => user_id, /^\h{32}$/, *rest if image_type == "background"
        @user_id = user_id

      # https://i.pximg.net/img-original/img/2024/07/24/08/46/41/120834265_ugoira0.png
      in /^\d+$/ => work_id, /^ugoira(\d+)$/
        @work_id = work_id
        @ugoira_frame = $1.to_i

      # https://i.pximg.net/img-original/img/2026/03/20/14/30/40/142520613-15ca79b1a148b305fcc73d45564b51b2_ugoira0.jpg
      in /^\d+-\h{32}$/ => id_hash, /^ugoira(\d+)$/
        @work_id, @image_hash = id_hash.split("-")
        @ugoira_frame = $1.to_i

      # https://i.pximg.net/img-zip-ugoira/img/2026/03/20/14/30/40/142520613-15ca79b1a148b305fcc73d45564b51b2_ugoira600x600.zip
      in /^\d+-\h{32}$/ => id_hash, /^ugoira/
        @work_id, @image_hash = id_hash.split("-")

      # https://i.pximg.net/c/240x240/img-master/img/2017/04/04/08/57/38/62247364_master1200.jpg
      # http://i2.pixiv.net/img18/img/evazion/14901720.png
      # http://i2.pixiv.net/img18/img/evazion/14901720_m.png
      # http://i2.pixiv.net/img18/img/evazion/14901720_s.png
      # http://i1.pixiv.net/img-inf/img/2011/05/01/23/28/04/18557054_64x64.jpg
      # http://i1.pixiv.net/img-inf/img/2011/05/01/23/28/04/18557054_s.png
      # https://i.pximg.net/img-zip-ugoira/img/2016/04/09/14/25/29/56268141_ugoira1920x1080.zip
      in /^\d+$/ => work_id, *rest
        @work_id = work_id

      # http://i4.pixiv.net/img96/img/masao_913555/novel/4472318.jpg
      else
        nil
      end
    end

    def image_url?
      # https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png
      # https://i-f.pximg.net/img-original/img/2020/02/19/00/40/18/79584713_p0.png
      # https://i2.pixiv.net/img04/img/syounen_no_uta/46170939_p0.jpg
      # http://img18.pixiv.net/img/evazion/14901720.png
      host.in?(%w[i.pximg.net i-f.pximg.net]) || host.match?(/\A(i\d+|img\d+)\.pixiv\.net\z/)
    end

    def ugoira_zip_url? #: bool
      # https://i.pximg.net/img-zip-ugoira/img/2024/07/24/08/46/41/120834265_ugoira600x600.zip
      # https://i.pximg.net/img-zip-ugoira/img/2024/07/24/08/46/41/120834265_ugoira1920x1080.zip
      image_type == "img-zip-ugoira"
    end

    def ugoira_frame_url? #: bool
      # https://i.pximg.net/c/48x48/img-master/img/2024/07/24/08/46/41/120834265_square1200.jpg
      # https://i.pximg.net/c/250x250_80_a2/img-master/img/2024/07/24/08/46/41/120834265_square1200.jpg
      # https://i.pximg.net/c/540x540_70/img-master/img/2024/07/24/08/46/41/120834265_master1200.jpg
      # https://i.pximg.net/img-master/img/2024/07/24/08/46/41/120834265_master1200.jpg
      # https://i.pximg.net/img-original/img/2024/07/24/08/46/41/120834265_ugoira0.png
      image_type.in?(%w[img-original img-master]) && page.nil?
    end

    def full_image_url #: String?
      # https://i.pximg.net/img-original/img/2024/07/24/08/46/41/120834265_ugoira0.png
      if ugoira_frame_url? && ugoira_frame.present?
        ugoira_frame_url(ugoira_frame)

      # https://i.pximg.net/img-zip-ugoira/img/2024/07/24/08/46/41/120834265_ugoira1920x1080.zip
      elsif ugoira_zip_url?
        ugoira_zip_url

      # https://i.pximg.net/c/ic0:400:1280/img-original/img/2010/10/20/00/11/54/13992705_p0.png
      # https://i.pximg.net/img-original/img/2014/10/03/18/10/20/46324488_p0.png
      # https://i-f.pximg.net/img-original/img/2020/02/19/00/40/18/79584713_p0.png
      # http://i1.pixiv.net/novel-cover-original/img/2016/11/11/20/11/46/7463785_0e2446dc1671dd3a4937dfaee39c227f.jpg
      # https://i.pximg.net/novel-cover-original/img/2018/04/02/19/38/29/9434677_6ab6c651d5568ff39e2ba6ab45edaf28.jpg
      # https://i.pximg.net/novel-cover-original/img/2022/10/23/17/33/05/ci18588585_2332b5586ce5a9b039859254b6b220d4.jpg
      # https://i.pximg.net/novel-cover-original/img/2022/10/23/17/31/13/sci9593812_3eb12772f4715a9700d44ffee1107adc.jpg
      # https://i.pximg.net/novel-cover-original/img/2022/11/02/10/04/22/tei62073304808_46e2ad585d3b76d042a1f12ea49625e5.jpg
      # https://i.pximg.net/background/img/2024/11/08/13/57/28/16699330_6c8a2ddee87ea8584a83f51301552f62.jpg
      elsif image_url? && image_type.in?(%w[img-original novel-cover-original background]) && date.present?
        "https://i.pximg.net/#{image_type}/img/#{date.join("/")}/#{basename}"
      end
    end

    def candidate_full_image_urls #: Array[String]
      return [] unless image_url? && date.present?

      # https://i.pximg.net/c/250x250_80_a2/img-master/img/2026/03/01/07/35/25/141762848-757d4d64b92a41c496c04aa34ae56855_p0_square1200.jpg
      # https://i.pximg.net/img-original/img/2026/03/01/07/35/25/141762848-757d4d64b92a41c496c04aa34ae56855_p0.jpg
      if image_hash.present? && work_id.present? && page.present?
        %w[jpg png gif].map { |ext| "https://i.pximg.net/img-original/img/#{date.join("/")}/#{work_id}-#{image_hash}_p#{page}.#{ext}" }

      # https://i.pximg.net/c/250x250_80_a2/img-master/img/2014/10/29/09/27/19/46785915_p0_square1200.jpg
      # https://i.pximg.net/c/360x360_70/custom-thumb/img/2022/03/08/00/00/56/96755248_p0_custom1200.jpg
      # https://i.pximg.net/img-master/img/2014/10/03/18/10/20/46324488_p0_master1200.jpg
      # https://i.pximg.net/custom-thumb/img/2022/03/08/00/00/56/96755248_p0_custom1200.jpg
      elsif work_id.present? && page.present?
        %w[jpg png gif].map { |ext| "https://i.pximg.net/img-original/img/#{date.join("/")}/#{work_id}_p#{page}.#{ext}" }

      # https://i.pximg.net/img-master/img/2024/07/24/08/46/41/120834265_master1200.jpg
      elsif ugoira_frame_url?
        %w[jpg png gif].map { |ext| ugoira_frame_url(0, ext) }

      # https://i.pximg.net/c/600x600/novel-cover-master/img/2022/10/23/17/33/05/ci18588585_2332b5586ce5a9b039859254b6b220d4_master1200.jpg
      # https://i.pximg.net/c/480x960/novel-cover-master/img/2022/10/23/17/31/13/sci9593812_3eb12772f4715a9700d44ffee1107adc_master1200.jpg
      # https://i.pximg.net/c/1200x1200/novel-cover-master/img/2022/11/02/10/04/22/tei62073304808_46e2ad585d3b76d042a1f12ea49625e5_master1200.jpg
      elsif image_type == "novel-cover-master" && filename.to_s.match?(/\A[a-z]*\d+_\h{32}/)
        %w[jpg png gif].map { |ext| "https://i.pximg.net/novel-cover-original/img/#{date.join("/")}/#{filename[/^[a-z]*\d+_\h{32}/]}.#{ext}" }
      else
        []
      end
    end

    def is_ugoira? #: bool
      ugoira_zip_url? || ugoira_frame_url?
    end

    def ugoira_zip_url #: String?
      if is_ugoira? && work_id.present? && image_hash.present?
        "https://i.pximg.net/img-zip-ugoira/img/#{date.join("/")}/#{work_id}-#{image_hash}_ugoira1920x1080.zip?original"
      elsif is_ugoira? && work_id.present?
        "https://i.pximg.net/img-zip-ugoira/img/#{date.join("/")}/#{work_id}_ugoira1920x1080.zip?original"
      end
    end

    #: (?Integer n, ?String? ext) -> String?
    def ugoira_frame_url(n = 0, ext = file_ext)
      "https://i.pximg.net/img-original/img/#{date.join("/")}/#{work_id}_ugoira#{n}.#{ext}" if ugoira_frame_url?
    end

    def image_sample?
      image_url? && !full_image_url?
    end

    def full_image_url? #: bool
      image_type.in?(%w[img-original novel-cover-original imgaz]) ||
        (ugoira_zip_url? && to_s == ugoira_zip_url) ||
        (image_type == "background" && to_s == full_image_url)
    end

    def bad_link?
      image_url? && page_url.nil? && profile_url.nil?
    end

    def page_url
      if work_id.present?
        "https://www.pixiv.net/artworks/#{work_id}"
      elsif novel_id.present?
        "https://www.pixiv.net/novel/show.php?id=#{novel_id}"
      elsif novel_series_id.present?
        "https://www.pixiv.net/novel/series/#{novel_series_id}"
      end
    end

    def profile_url
      if user_id.present?
        "https://www.pixiv.net/users/#{user_id}"
      elsif username.present?
        "https://www.pixiv.net/stacc/#{username}"
      end
    end

    def sorting_priority
      0
    end

    def secondary_url?
      profile_url? && user_id.blank?
    end

    def parsed_date #: Time?
      # Dates in image URLs are in JST (UTC+9)
      Time.new(*date, "+09:00").utc if date.present?
    rescue ArgumentError, RangeError
      nil
    end

    def extractor_class
      redirect_url.present? ? Source::Extractor::URLShortener : Source::Extractor::Pixiv
    end
  end
end
