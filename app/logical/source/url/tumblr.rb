# frozen_string_literal: true

class Source::URL::Tumblr < Source::URL
  site "Tumblr" do
    url "https://www.tumblr.com"
    domains %w[tumblr.com tmblr.co]

    credential :consumer_key, default: Danbooru.config.tumblr_consumer_key, help: %{Your Tumblr consumer key. Register a new application at https://www.tumblr.com/oauth/register then copy your consumer key from https://www.tumblr.com/oauth/apps.}
  end

  extractors { [Source::Extractor::Tumblr, Source::Extractor::URLShortener] }

  IMAGE_SIZES = %w[1280 720 640 540 500h 500 400 250 100]
  RESERVED_NAMES = %w[about app blog dashboard developers explore following jobs likes login logo policy press register security settings tagged tips]
  BLOG_NAME_REGEX = /\A[a-zA-Z0-9-]+\z/ # pizza-and-ramen

  attr_reader :work_id, :blog_name, :blog_id, :full_image_url, :redirect_id #: String?
  attr_reader :candidate_full_image_urls #: Array[String]?

  def self.match?(url)
    url.domain.in?(%w[tumblr.com tmblr.co])
  end

  def parse
    case [subdomain, domain, *path_segments]

    # https://66.media.tumblr.com/168dabd09d5ad69eb5fedcf94c45c31a/3dbfaec9b9e0c2e3-72/s640x960/bf33a1324f3f36d2dc64f011bfeab4867da62bc8.png
    # https://66.media.tumblr.com/5a2c3fe25c977e2281392752ab971c90/3dbfaec9b9e0c2e3-92/s500x750/4f92bbaaf95c0b4e7970e62b1d2e1415859dd659.png
    # https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s540x810/6433414944c280dfd6e8bb482e1d9f6466433901.pnj
    # https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s540x810/6433414944c280dfd6e8bb482e1d9f6466433901.png
    in _, "tumblr.com", /^\h{32}$/ => subdir1, /^\h{16}-[a-z0-9]{2}$/ => subdir2, /^s\d+x\d+$/, /\A\h+\.\w+\z/
      max_size = 21_000
      ext = (file_ext == "pnj") ? "png" : file_ext
      @full_image_url = "https://#{host}/#{subdir1}/#{subdir2}/s#{max_size}x#{max_size}/#{filename}.#{ext}"

    # https://va.media.tumblr.com/tumblr_rjoh0hR8Xe1teimlz_720.mp4 (original: https://va.media.tumblr.com/tumblr_rjoh0hR8Xe1teimlz.mp4)
    # https://vtt.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4
    in _, "tumblr.com", /\A(tumblr_\w+)_\d+\.mp4\z/ if image_url?
      @candidate_full_image_urls = ["https://va.media.tumblr.com/#{$1}.mp4"]

    # http://data.tumblr.com/07e7bba538046b2b586433976290ee1f/tumblr_o3gg44HcOg1r9pi29o1_raw.jpg
    # https://40.media.tumblr.com/de018501416a465d898d24ad81d76358/tumblr_nfxt7voWDX1rsd4umo1_r23_1280.jpg
    # https://media.tumblr.com/de018501416a465d898d24ad81d76358/tumblr_nfxt7voWDX1rsd4umo1_r23_raw.jpg
    # https://66.media.tumblr.com/2c6f55531618b4335c67e29157f5c1fc/tumblr_pz4a44xdVj1ssucdno1_1280.png
    # https://68.media.tumblr.com/ee02048f5578595badc95905e17154b4/tumblr_inline_ofbr4452601sk4jd9_250.gif
    # https://media.tumblr.com/ee02048f5578595badc95905e17154b4/tumblr_inline_ofbr4452601sk4jd9_500.gif
    # https://66.media.tumblr.com/b9395771b2d0435fe4efee926a5a7d9c/tumblr_pg2wu1L9DM1trd056o2_500h.png
    # https://media.tumblr.com/701a535af224f89684d2cfcc097575ef/tumblr_pjsx70RakC1y0gqjko1_1280.pnj
    # https://64.media.tumblr.com/4b7fecf9a5a8284fbaefb051a2369b55/tumblr_npozqfwc9h1rt6u7do1_r1_540.gifv
    #
    # https://25.media.tumblr.com/tumblr_m2dxb8aOJi1rop2v0o1_500.png
    # https://media.tumblr.com/tumblr_m2dxb8aOJi1rop2v0o1_1280.png
    # https://media.tumblr.com/0DNBGJovY5j3smfeQs8nB53z_500.jpg
    # https://media.tumblr.com/tumblr_m24kbxqKAX1rszquso1_1280.jpg
    in _, "tumblr.com", *subdirs, _ if image_url? && filename&.split("_")&.last&.in?(IMAGE_SIZES + ["raw"])
      @candidate_full_image_urls = IMAGE_SIZES.map do |size|
        ext = (file_ext == "pnj") ? "png" : file_ext
        file = filename.split("_").slice(0..-2).join("_")
        ["https://media.tumblr.com", *subdirs, "#{file}_#{size}.#{ext}"].join("/")
      end

    # https://marmaladica.tumblr.com/post/188237914346/saved
    # https://emlan.tumblr.com/post/189469423572/kuro-attempts-to-buy-a-racy-book-at-comiket-but
    # https://superboin.tumblr.com/post/141169066579/photoset_iframe/superboin/tumblr_o45miiAOts1u6rxu8/500/false
    # https://make-do5.tumblr.com/post/619663949657423872
    # http://raspdraws.tumblr.com/image/70021467381
    # https://yra.sixc.me/post/736364675654123520/the-divorce-is-going-well-original
    in _, _, ("post" | "image"), /^\d+$/ => work_id, *rest unless image_url?
      @blog_name = subdomain if domain == "tumblr.com" && subdomain != "www"
      @work_id = work_id

    # https://tumblr.com/munespice/683613396085719040 # new dashboard links
    # https://www.tumblr.com/yamujiburo/682910938493599744/will-tumblr-let-me-keep-this-up
    # https://at.tumblr.com/pizza-and-ramen/118684413624/uqndb20nkyob
    in (nil | "www" | "at"), "tumblr.com", BLOG_NAME_REGEX => blog_name, /^\d+$/ => work_id, *rest
      @blog_name = blog_name
      @work_id = work_id

    # https://at.tumblr.com/everythingfox/everythingfox-so-sleepy/d842mqsx8lwd
    in "at", "tumblr.com", BLOG_NAME_REGEX => blog_name, title, _
      @blog_name = blog_name

    # https://www.tumblr.com/blog/view/t:0COK151uIXGkmk2AhdVXJA
    in (nil | "www"), "tumblr.com", "blog", "view", /\At:[A-Za-z0-9_-]+\z/ => blog_id, *rest
      @blog_id = blog_id.sub("t:", "")

    # https://www.tumblr.com/blog/view/artofelaineho/187614935612  # old dashboard links
    in (nil | "www"), "tumblr.com", "blog", "view", BLOG_NAME_REGEX => blog_name, /^\d+$/ => work_id
      @blog_name = blog_name
      @work_id = work_id

    # https://www.tumblr.com/blog/view/artofelaineho
    # https://tumblr.com/blog/view/artofelaineho
    in (nil | "www"), "tumblr.com", "blog", "view", BLOG_NAME_REGEX => blog_name
      @blog_name = blog_name

    # https://www.tumblr.com/blog/artofelaineho
    # http://tumblr.com/blog/kervalchan
    in (nil | "www"), "tumblr.com", "blog", BLOG_NAME_REGEX => blog_name
      @blog_name = blog_name

    # https://www.tumblr.com/dashboard/blog/kohirasan/136686983240
    in (nil | "www"), "tumblr.com", "dashboard", "blog", BLOG_NAME_REGEX => blog_name, /\A\d+\z/ => work_id
      @blog_name = blog_name
      @work_id = work_id

    # https://www.tumblr.com/dashboard/blog/dankwartart
    # https://tumblr.com/dashboard/blog/dankwartart
    in (nil | "www"), "tumblr.com", "dashboard", "blog", BLOG_NAME_REGEX => blog_name
      @blog_name = blog_name

    # https://www.tumblr.com/tawni-tailwind
    # https://tumblr.com/tawni-tailwind
    in (nil | "www"), "tumblr.com", BLOG_NAME_REGEX => blog_name unless blog_name.downcase.in?(RESERVED_NAMES)
      @blog_name = blog_name

    # https://at.tumblr.com/cyanideqpoison/u2czj612ttzq
    in "at", "tumblr.com", BLOG_NAME_REGEX => blog_name, _
      @blog_name = blog_name

    # https://rosarrie.tumblr.com/archive
    # https://solisnotte.tumblr.com/about
    # http://whereisnovember.tumblr.com/tagged/art
    in _, "tumblr.com", *rest unless image_url? || subdomain.in?(%w[www assets])
      @blog_name = subdomain

    # https://tmblr.co/ZdPV4t2OHwdv5
    in _, "tmblr.co", redirect_id
      @redirect_id = redirect_id

    # https://static.tumblr.com/923d3a1b85bdabcb6276ea921911497f/w3ze2u2/mdHpc3im5/tumblr_static_cd6gq50ia8oc8s04kcok44gkc.jpg (page: https://eierschecke-gp.tumblr.com)
    else
      nil
    end
  end

  def extractor_class
    # https://tmblr.co/ZdPV4t2OHwdv5
    redirect_id.present? ? Source::Extractor::URLShortener : Source::Extractor::Tumblr
  end

  def image_url?
    # http://data.tumblr.com/07e7bba538046b2b586433976290ee1f/tumblr_o3gg44HcOg1r9pi29o1_raw.jpg
    # https://40.media.tumblr.com/de018501416a465d898d24ad81d76358/tumblr_nfxt7voWDX1rsd4umo1_r23_1280.jpg
    # https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl.mp4
    # https://static.tumblr.com/923d3a1b85bdabcb6276ea921911497f/w3ze2u2/mdHpc3im5/tumblr_static_cd6gq50ia8oc8s04kcok44gkc.jpg
    # https://vtt.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4 (redirects to https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4)
    subdomain.to_s.ends_with?(".media") || subdomain.to_s.in?(%w[data media static vtt])
  end

  def page_url
    "#{profile_url}/post/#{work_id}" if profile_url.present? && work_id.present?
  end

  def profile_url
    if blog_name.present?
      "https://#{blog_name}.tumblr.com"
    elsif blog_id.present?
      "https://www.tumblr.com/blog/view/t:#{blog_id}"

    # https://yra.sixc.me
    elsif !domain.in?(%w[tumblr.com tmblr.co])
      site
    end
  end
end
