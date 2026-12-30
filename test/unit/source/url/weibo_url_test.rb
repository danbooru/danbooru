require "test_helper"

module Source::Tests::URL
  class WeiboUrlTest < ActiveSupport::TestCase
    context "Weibo URLs" do
      should be_image_url(
        "http://ww1.sinaimg.cn/large/69917555gw1f6ggdghk28j20c87lbhdt.jpg",
        "http://ww4.sinaimg.cn/mw690/77a2d531gw1f4u411ws3aj20m816fagg.jpg",
        "https://wx4.sinaimg.cn/orj360/e3930166gy1g546bz86cij20u00u040y.jpg",
        "https://wx1.sinaimg.cn/original/7004ec1cly1ge9dcbsw4lj20jg2ir7wh.jpg",
        "https://f.video.weibocdn.com/o0/wPhyi3dIlx086mr8Md3y01041200xT4N0E010.mp4?label=mp4_1080p&template=1080x1920.24.0&media_id=4914351942074379&tp=8x8A3El:YTkl0eM8&us=0&ori=1&bf=4&ot=v&ps=3lckmu&uid=3ZoTIp&ab=,3601-g32,8143-g0,8013-g0,3601-g32,3601-g37&Expires=1716316057&ssig=uW43Bg6Lo1&KID=unistore,video",
        "https://f.us.sinaimg.cn/003K8vB7lx07rz92ubWg010412002UHB0E010.mp4?label=mp4_1080p&template=1920x1080.20.0&media_id=4339747921802209&tp=8x8A3El:YTkl0eM8&us=0&ori=1&bf=4&ot=h&lp=00002g58dE&ps=mZ6WB&uid=zszavag&ab=13038-g0,&Expires=1716411960&ssig=qmkXwFd%2B1m&KID=unistore,video",
      )

      should be_page_url(
        "http://tw.weibo.com/1300957955/3786333853668537",
        "http://photo.weibo.com/2125874520/wbphotos/large/mid/4194742441135220/pid/7eb64558gy1fnbryb5nzoj20dw10419t",
        "http://weibo.com/3357910224/EEHA1AyJP",
        "https://www.weibo.com/5501756072/IF9fugHzj?from=page_1005055501756072_profile&wvr=6&mod=weibotime",
        "https://www.weibo.com/detail/4676597657371957",
        "https://m.weibo.cn/detail/4506950043618873",
        "https://m.weibo.cn/status/J33G4tH1B",
      )

      should be_profile_url(
        "https://www.weibo.com/u/5501756072",
        "https://m.weibo.cn/u/5501756072",
        "https://m.weibo.cn/profile/5501756072",
        "https://www.weibo.com/p/1005055399876326",
        "https://www.weibo.com/5501756072",
        "https://www.weibo.com/endlessnsmt",
        "https://www.weibo.com/4ubergine/photos",
        "https://www.weibo.com/n/小小男爵不要坑",
      )

      should be_secondary_url(
        "https://www.weibo.com/u/5501756072",
        "https://www.weibo.com/5501756072",
        "https://www.weibo.com/p/1005055399876326",
      )

      should_not be_secondary_url(
        "https://www.weibo.com/endlessnsmt",
        "https://www.weibo.com/4ubergine/photos",
        "https://www.weibo.com/n/小小男爵不要坑",
      )

      should_not be_profile_url(
        "https://weibo.com/u/",
        "https://weibo.cn/sinaurl?u=https%3A%2F%2Fwww.google.com",
      )

      should be_bad_source(
        "https://weibo.cn/sinaurl?u=https%3A%2F%2Fwww.google.com",
        "https://t.cn/A6pONxY1",
      )

      should parse_url("https://www.weibo.com/3150932560/H4cFbeKKA?from=page_1005053150932560_profile&wvr=6&mod=weibotime").into(
        page_url: "https://www.weibo.com/3150932560/H4cFbeKKA",
      )

      should parse_url("https://photo.weibo.com/2125874520/wbphotos/large/mid/4242129997905387/pid/7eb64558ly1friyzhj44lj20dw2qxe81").into(
        page_url: "https://m.weibo.cn/detail/4242129997905387",
      )

      should parse_url("https://m.weibo.cn/status/4173757483008088?luicode=20000061&lfid=4170879204256635").into(
        page_url: "https://m.weibo.cn/status/4173757483008088",
      )

      should parse_url("https://tw.weibo.com/SEINEN/4098035921690224").into(
        page_url: "https://m.weibo.cn/detail/4098035921690224",
      )

      should parse_url("https://share.api.weibo.cn/share/304950356,4767694689143828.html").into(illust_long_id: "4767694689143828", illust_id: "4767694689143828", page_url: "https://m.weibo.cn/detail/4767694689143828")
      should parse_url("https://www.weibo.com/5501756072/J2UNKfbqV").into(illust_id: "J2UNKfbqV", extractor_class: Source::Extractor::Weibo)
      should parse_url("https://t.cn/A6c3ZAE3", "http://weibo.cn/sinaurl?u=https%3A%2F%2Fwww.google.com").into(extractor_class: Source::Extractor::URLShortener)

      should parse_url("https://f.us.sinaimg.cn/003K8vB7lx07rz92ubWg010412002UHB0E010.mp4?label=mp4_1080p&template=1920x1080.20.0&media_id=4339747921802209&tp=8x8A3El:YTkl0eM8&us=0&ori=1&bf=4&ot=h&lp=00002g58dE&ps=mZ6WB&uid=zszavag&ab=13038-g0,&Expires=1716411960&ssig=qmkXwFd%2B1m&KID=unistore,video").into(
        full_image_url: "https://f.us.sinaimg.cn/003K8vB7lx07rz92ubWg010412002UHB0E010.mp4?Expires=1716411960&ssig=qmkXwFd%2B1m&KID=unistore,video",
      )
    end

    should parse_url("http://ww1.sinaimg.cn/large/69917555gw1f6ggdghk28j20c87lbhdt.jpg").into(site_name: "Weibo")

    should parse_url("https://weibo.com/5501756072/profile").into(artist_short_id: "5501756072", illust_base62_id: nil, page_url: nil, profile_url: "https://www.weibo.com/u/5501756072")
    should parse_url("https://weibo.com/5501756072/fans").into(artist_short_id: "5501756072", illust_base62_id: nil, page_url: nil)
    should parse_url("https://weibo.com/5501756072/followers").into(artist_short_id: "5501756072", illust_base62_id: nil, page_url: nil)

    should parse_url("https://weibo.com/tv").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/TV").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/ajax/statuses").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/home").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/hot/weibo").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/ttarticle/p/show?id=2309404735657162703503").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/TTArticle/p/show?id=2309404735657162703503").into(username: nil, profile_url: nil)
    should parse_url("https://video.weibo.com/show?fid=1034:4914351942074379").into(username: nil, profile_url: nil)
    should parse_url("http://weibointl.api.weibo.com/share/186815811.html?weibo_id=4571261655324870").into(username: nil, profile_url: nil)
    should parse_url("https://m.weibo.cn/search?containerid=231522type%3D1").into(username: nil, profile_url: nil)
    should parse_url("https://passport.weibo.com/visitor/visitor").into(username: nil, profile_url: nil)

    should parse_url("https://s.weibo.com/weibo?q=%23fgo%23").into(username: nil, profile_url: nil)
    should parse_url("https://card.weibo.com/article/m/show/id/2309404735657162703503").into(username: nil, profile_url: nil)
    should parse_url("https://passport.weibo.com/sso/signin").into(username: nil, profile_url: nil)
    should parse_url("https://passport.weibo.cn/signin/login").into(username: nil, profile_url: nil)
    should parse_url("https://lottery.media.weibo.com/lottery/h5/history/list").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/newlogin?tabtype=weibo").into(username: nil, profile_url: nil)
    should parse_url("https://weibo.com/sorry").into(username: nil, profile_url: nil)
    should parse_url("https://tw.weibo.com/SEINEN").into(username: "SEINEN", profile_url: "https://www.weibo.com/SEINEN")
    should parse_url("https://m.weibo.cn/endlessnsmt").into(username: "endlessnsmt", profile_url: "https://www.weibo.com/endlessnsmt")
    should parse_url("https://WWW.WEIBO.COM/endlessnsmt").into(username: "endlessnsmt", profile_url: "https://www.weibo.com/endlessnsmt")
    should parse_url("https://www.weibo.com/foo%3F").into(username: nil, profile_url: nil)
    should parse_url("https://www.weibo.com/foo%FF").into(username: nil, profile_url: nil)
    should parse_url("https://www.weibo.com/..%2Ffoo").into(username: nil, profile_url: nil)
    should parse_url("https://www.weibo.com/foo%0Abar").into(username: nil, profile_url: nil)
  end
end
