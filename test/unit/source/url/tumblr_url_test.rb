require "test_helper"

module Source::Tests::URL
  class TumblrUrlTest < ActiveSupport::TestCase
    context "Tumblr URLs" do
      should be_image_url(
        "http://data.tumblr.com/07e7bba538046b2b586433976290ee1f/tumblr_o3gg44HcOg1r9pi29o1_raw.jpg",
        "https://40.media.tumblr.com/de018501416a465d898d24ad81d76358/tumblr_nfxt7voWDX1rsd4umo1_r23_1280.jpg",
        "https://media.tumblr.com/de018501416a465d898d24ad81d76358/tumblr_nfxt7voWDX1rsd4umo1_r23_raw.jpg",
        "https://66.media.tumblr.com/2c6f55531618b4335c67e29157f5c1fc/tumblr_pz4a44xdVj1ssucdno1_1280.png",
        "https://68.media.tumblr.com/ee02048f5578595badc95905e17154b4/tumblr_inline_ofbr4452601sk4jd9_250.gif",
        "https://media.tumblr.com/ee02048f5578595badc95905e17154b4/tumblr_inline_ofbr4452601sk4jd9_500.gif",
        "https://66.media.tumblr.com/b9395771b2d0435fe4efee926a5a7d9c/tumblr_pg2wu1L9DM1trd056o2_500h.png",
        "https://media.tumblr.com/701a535af224f89684d2cfcc097575ef/tumblr_pjsx70RakC1y0gqjko1_1280.pnj",
        "https://25.media.tumblr.com/tumblr_m2dxb8aOJi1rop2v0o1_500.png",
        "https://media.tumblr.com/tumblr_m2dxb8aOJi1rop2v0o1_1280.png",
        "https://media.tumblr.com/0DNBGJovY5j3smfeQs8nB53z_500.jpg",
        "https://media.tumblr.com/tumblr_m24kbxqKAX1rszquso1_1280.jpg",
        "https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl.mp4",
        "https://vtt.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4",
        "https://66.media.tumblr.com/168dabd09d5ad69eb5fedcf94c45c31a/3dbfaec9b9e0c2e3-72/s640x960/bf33a1324f3f36d2dc64f011bfeab4867da62bc8.png",
        "https://66.media.tumblr.com/5a2c3fe25c977e2281392752ab971c90/3dbfaec9b9e0c2e3-92/s500x750/4f92bbaaf95c0b4e7970e62b1d2e1415859dd659.png",
        "https://static.tumblr.com/923d3a1b85bdabcb6276ea921911497f/w3ze2u2/mdHpc3im5/tumblr_static_cd6gq50ia8oc8s04kcok44gkc.jpg",
        "https://25.media.tumblr.com/91719d337b218681abc48cdc24e",
      )

      should be_profile_url(
        "https://www.tumblr.com/tawni-tailwind",
        "https://www.tumblr.com/dashboard/blog/dankwartart",
        "https://www.tumblr.com/blog/artofelaineho",
        "https://www.tumblr.com/blog/view/artofelaineho",
        "https://www.tumblr.com/blog/view/t:0COK151uIXGkmk2AhdVXJA",
        "https://tumblr.com/tawni-tailwind",
        "https://tumblr.com/dashboard/blog/dankwartart",
        "https://tumblr.com/blog/kervalchan",
        "https://tumblr.com/blog/view/artofelaineho",
        "https://tumblr.com/blog/view/t:0COK151uIXGkmk2AhdVXJA",
        "https://rosarrie.tumblr.com/archive",
        "https://solisnotte.tumblr.com/about",
        "https://whereisnovember.tumblr.com/tagged/art",
      )

      should_not be_image_url(
        "https://tumblr.com",
        "https://www.tumblr.com",
        "https://yogurtmedia.tumblr.com/post/45732863347",
      )

      should_not be_page_url(
        "https://25.media.tumblr.com/91719d337b218681abc48cdc24e",
      )

      should_not be_profile_url(
        "https://25.media.tumblr.com/91719d337b218681abc48cdc24e",
      )

      should be_bad_source(
        "https://tmblr.co/ZdPV4t2OHwdv5",
      )

      should parse_url("https://octrain1020.tumblr.com/post/190713122589").into(
        page_url: "https://octrain1020.tumblr.com/post/190713122589",
      )

      should parse_url("https://octrain1020.tumblr.com/image/190713122589").into(
        page_url: "https://octrain1020.tumblr.com/post/190713122589",
      )

      should parse_url("https://octrain1020.tumblr.com/image/190713122589#asd").into(
        page_url: "https://octrain1020.tumblr.com/post/190713122589",
      )

      should parse_url("https://superboin.tumblr.com/post/141169066579/photoset_iframe/superboin/tumblr_o45miiAOts1u6rxu8/500/false").into(
        page_url: "https://superboin.tumblr.com/post/141169066579",
      )

      should parse_url("https://at.tumblr.com/pizza-and-ramen/118684413624/uqndb20nkyob").into(
        page_url: "https://pizza-and-ramen.tumblr.com/post/118684413624",
      )

      should parse_url("https://www.tumblr.com/dashboard/blog/kohirasan/136686983240").into(
        page_url: "https://kohirasan.tumblr.com/post/136686983240",
        profile_url: "https://kohirasan.tumblr.com",
      )

      should parse_url("https://vtt.tumblr.com/tumblr_pgohk0TjhS1u7mrsl_480.mp4").into(
        candidate_full_image_urls: %w[https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl.mp4],
        page_url: nil,
        profile_url: nil,
      )

      should parse_url("https://octrain1020.tumblr.com/").into(
        page_url: nil,
        blog_name: "octrain1020",
      )

      should parse_url("https://at.tumblr.com/cyanideqpoison/u2czj612ttzq").into(
        profile_url: "https://cyanideqpoison.tumblr.com",
      )

      should parse_url("https://www.tumblr.com/blog/view/t:0COK151uIXGkmk2AhdVXJA").into(
        blog_id: "0COK151uIXGkmk2AhdVXJA",
      )

      should parse_url("https://www.tumblr.com/blog/view/t:0COK151uIXGkmk2AhdVXJA%2F..%2Flogin").into(
        blog_id: nil,
        profile_url: nil,
      )

      should parse_url("https://tmblr.co/MFo4GElpBhEYyhSYxUuPqRA").into(
        redirect_id: "MFo4GElpBhEYyhSYxUuPqRA",
        profile_url: nil,
      )

      should parse_url("https://tmblr.co/ZdPV4t2OHwdv5").into(
        page_url: nil,
        profile_url: nil,
      )

      should parse_url("https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s540x810/6433414944c280dfd6e8bb482e1d9f6466433901.pnj").into(full_image_url: "https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s21000x21000/6433414944c280dfd6e8bb482e1d9f6466433901.png")
      should parse_url("https://va.media.tumblr.com/tumblr_rjoh0hR8Xe1teimlz_720.mp4").into(candidate_full_image_urls: %w[https://va.media.tumblr.com/tumblr_rjoh0hR8Xe1teimlz.mp4])
      should parse_url("https://va.media.tumblr.com/tumblr_pgohk0TjhS1u7mrsl.mp4").into(candidate_full_image_urls: nil)
      should parse_url("https://at.tumblr.com/everythingfox/everythingfox-so-sleepy/d842mqsx8lwd").into(blog_name: "everythingfox", profile_url: "https://everythingfox.tumblr.com")
      should parse_url("https://www.tumblr.com/blog/view/artofelaineho/187614935612").into(blog_name: "artofelaineho", work_id: "187614935612", page_url: "https://artofelaineho.tumblr.com/post/187614935612")
      should parse_url("https://tmblr.co/ZdPV4t2OHwdv5").into(extractor_class: Source::Extractor::URLShortener)
      should parse_url("https://www.tumblr.com/post/123").into(blog_name: nil, page_url: nil, profile_url: nil)

      should "use the site as the profile URL for a blog with a custom domain" do
        assert_equal("https://yra.sixc.me", Source::URL::Tumblr.new("https://yra.sixc.me/post/188329187312").profile_url)
      end
    end

    should parse_url("http://data.tumblr.com/07e7bba538046b2b586433976290ee1f/tumblr_o3gg44HcOg1r9pi29o1_raw.jpg").into(site_name: "Tumblr")

    context "Malformed URLs" do
      should parse_url("https://www.tumblr.com/evil.com%5C").into(profile_url: nil)
      should parse_url("https://www.tumblr.com/evil.com%5C/123").into(page_url: nil)
      should parse_url("https://www.tumblr.com/dashboard/blog/evil.com%5C/123").into(page_url: nil, profile_url: nil)
      should parse_url("https://www.tumblr.com/dashboard/blog/kohirasan/123abc").into(page_url: nil)
      should parse_url("https://www.tumblr.com/blog/view/evil.com%3A1").into(profile_url: nil)
      should parse_url("https://www.tumblr.com/blog/foo@evil.com").into(profile_url: nil)
      should parse_url("https://64.media.tumblr.com/3da3970775ba820dbc80ef3c5dae479e/dcc12b025632aa86-5f/s540x810/abc").into(full_image_url: nil)
    end

    should parse_url("https://www.tumblr.com/likes").into(blog_name: nil, profile_url: nil)
    should parse_url("https://www.tumblr.com/Likes").into(blog_name: nil, profile_url: nil)
    should parse_url("https://www.tumblr.com/following").into(blog_name: nil, profile_url: nil)
    should parse_url("https://assets.tumblr.com/").into(blog_name: nil, profile_url: nil)
    should parse_url("https://www.tumblr.com/tagged/touhou", "https://www.tumblr.com/search/touhou").into(page_url: nil, profile_url: nil)
  end
end
