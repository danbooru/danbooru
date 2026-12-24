require "test_helper"

module Source::Tests::Extractor
  class Fc2ExtractorTest < ActiveSupport::ExtractorTestCase
    context "A blog sample image URL" do
      strategy_should_work(
        "https://blog-imgs-119.fc2.com/n/i/y/niyamalog/bokuomapops.jpg",
        image_urls: %w[https://blog-imgs-119.fc2.com/n/i/y/niyamalog/bokuomapop.jpg],
        media_files: [{ file_size: 556_347 }],
        page_url: "http://niyamalog.blog.fc2.com/img/bokuomapop.jpg/",
        profile_url: "http://niyamalog.blog.fc2.com",
        profile_urls: %w[http://niyamalog.blog.fc2.com],
        display_name: nil,
        username: "niyamalog",
        other_names: ["niyamalog"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A blog full image URL" do
      strategy_should_work(
        "http://blog-imgs-99-origin.fc2.com/h/7/2/h723/idkdldss.jpg",
        image_urls: %w[http://blog-imgs-99-origin.fc2.com/h/7/2/h723/idkdldss.jpg],
        media_files: [{ file_size: 848_735 }],
        page_url: "http://h723.blog.fc2.com/img/idkdldss.jpg/",
        profile_url: "http://h723.blog.fc2.com",
        profile_urls: %w[http://h723.blog.fc2.com],
        display_name: nil,
        username: "h723",
        other_names: ["h723"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A deleted image URL" do
      strategy_should_work(
        "http://blog-imgs-32-origin.fc2.com/c/o/n/connyac/20100314032806e94.jpg",
        image_urls: %w[http://blog-imgs-32-origin.fc2.com/c/o/n/connyac/20100314032806e94.jpg],
        page_url: nil,
        profile_url: "http://connyac.blog.fc2.com",
        profile_urls: %w[http://connyac.blog.fc2.com],
        display_name: nil,
        username: "connyac",
        other_names: ["connyac"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A blog post with a mobile version" do
      strategy_should_work(
        "https://niyamalog.blog.fc2.com/blog-entry-3.html",
        image_urls: %w[
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/bokuomapop.jpg
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/20180824171514638.jpg
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/20180824171512954.jpg
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/20180824171513acd.jpg
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/201808241715095fb.jpg
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/20180824171510941.jpg
          https://blog-imgs-119.fc2.com/n/i/y/niyamalog/20180824171507829.jpg
        ],
        media_files: [
          { file_size: 556_347 },
          { file_size: 369_435 },
          { file_size: 770_209 },
          { file_size: 305_289 },
          { file_size: 886_461 },
          { file_size: 351_217 },
          { file_size: 245_744 },
        ],
        page_url: "http://niyamalog.blog.fc2.com/blog-entry-3.html",
        profile_url: "http://niyamalog.blog.fc2.com",
        profile_urls: %w[http://niyamalog.blog.fc2.com],
        display_name: nil,
        username: "niyamalog",
        other_names: ["niyamalog", "おやま"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "僕のおまわりさん販促用ペーパーなど",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          僕のおまわりさんの発売日から1年経過しましたので前回同様
          電子版のおまけ以外の特典を公開いたします～。

          紙ペーパーはなくなり次第配布終了なのですが電子ですと配信が続く限り
          特典はずっとつきますので、申し訳ありませんがその辺はご理解いただければと思います。
          割引キャンペーンの時とかに気が向いたら電子版もよろしくお願いいたします・・・！

          "[image]":[http://niyamalog.blog.fc2.com/img/bokuomapop.jpg/]
          書店用ＰＯＰ

          "[image]":[http://niyamalog.blog.fc2.com/img/20180824171514638.jpg/]
          ▲特約店さま用ペーパー

          "[image]":[http://niyamalog.blog.fc2.com/img/20180824171512954.jpg/]
          "[image]":[http://niyamalog.blog.fc2.com/img/20180824171513acd.jpg/]
          ▲コミコミさま両面カード

          "[image]":[http://niyamalog.blog.fc2.com/img/201808241715095fb.jpg/]

          "[image]":[http://niyamalog.blog.fc2.com/img/20180824171510941.jpg/]
          ▲とらのあなさま両面カード

          "[image]":[http://niyamalog.blog.fc2.com/img/20180824171507829.jpg/]
          ▲アニメイトさま用イラストカード

          ※個人的にプリントアウトしてお手元にお持ち頂くのは全くかまいませんが
          プリントアウトしたものをネットオークションやフリマアプリなどに出品するのは
          やめてくださいね～～

          現在momentで連載中の僕のおまわりさん続編もあと2話ほどで最終回をむかえますが（全5話です）
          誠治と晋とチコたんを最後まで見守ってくださるとうれしいです

          発売中のドラマCDも宜しくお願いたします！！
        EOS
      )
    end

    context "A blog post without a mobile version" do
      strategy_should_work(
        "https://killfuckdie.blog.fc2.com/blog-entry-207.html",
        image_urls: [],
        page_url: "http://killfuckdie.blog.fc2.com/blog-entry-207.html",
        profile_url: "http://killfuckdie.blog.fc2.com",
        profile_urls: %w[http://killfuckdie.blog.fc2.com],
        display_name: nil,
        username: "killfuckdie",
        other_names: ["killfuckdie"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A blog post with a nonstandard mobile version" do
      strategy_should_work(
        "http://oekakigakusyuu.blog97.fc2.com/blog-entry-320.html",
        image_urls: [],
        page_url: "http://oekakigakusyuu.blog.fc2.com/blog-entry-320.html",
        profile_url: "http://oekakigakusyuu.blog.fc2.com",
        profile_urls: %w[http://oekakigakusyuu.blog.fc2.com],
        display_name: nil,
        username: "oekakigakusyuu",
        other_names: ["oekakigakusyuu"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A fc2blog.us blog post" do
      strategy_should_work(
        "http://swordsouls.blog131.fc2blog.us/blog-entry-376.html",
        image_urls: %w[http://blog-imgs-57.fc2blog.us/s/w/o/swordsouls/20141009132121fb7.jpg],
        media_files: [{ file_size: 233_495 }],
        page_url: "http://swordsouls.blog.fc2blog.us/blog-entry-376.html",
        profile_url: "http://swordsouls.blog.fc2blog.us",
        profile_urls: %w[http://swordsouls.blog.fc2blog.us],
        display_name: nil,
        username: "swordsouls",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "看板姫♡",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "[image]":[http://s20.postimg.org/8szg5q37f/image.png]

          【七つの大罪】

          收看纪念~动画相当不错~好久不见的超级王道展开让我也好好的燃了一把！~自己一直都很喜欢这样的王道热血动画，比如【妖精的尾巴】【海贼王】等等这些包括漫画在内我都是一直在追的~

          很久以前在看【妖尾】的时候就有过一起2个作者一起联合画了一个短篇，自己是在那个时候知道这个作品的，不过并没有看漫画，不过这次看完动画之后完全燃起来了~目前在忍住没去看漫画~

          主角的设定以及世界的设定也是自己很喜欢的类型的~这种中欧世界观的魔幻世界一直也是自己理想的异次元世界之一~然后最最最重要的是女主角非常非常可爱~从设定上就是直击我的爱好了~

          那坚强而纯真的性格，那完美的身材，完全是理想的女性角色了呢~虽然有点爱哭，不过在自己的信念上非常鉴定，而且同时也拥有不想牵扯无辜的他人的善良的心灵~自己目前对公主酱的好感非常高~超级期待之后的表现~

          然后就是霍克酱www好久没看到这么萌的宠物角色了~吐槽也很犀利~存在感也超强~就算旁边站着一个几乎完美无瑕的公主酱也无法掩盖它的存在感wwww

          目前虽然才一集，不过就音乐，设定，战斗，画面等等所有因素综合起来这个作品也是目前新番已出所有作品里面首屈一指的~强烈推荐没看过的朋友去好好的燃一下~

          PS：这个季度的作品目前给自己的感觉很不错~有好几部的第一集都非常有好感~强烈期待后续发展中(｀・ω・´)！
        EOS
      )
    end

    context "A blog post with a ?no=:id param" do
      strategy_should_work(
        "http://niyamalog.blog.fc2.com/?no=4",
        image_urls: %w[
          https://blog-imgs-129.fc2.com/n/i/y/niyamalog/ani1.jpg
          https://blog-imgs-129.fc2.com/n/i/y/niyamalog/20200307014414a17.jpg
          https://blog-imgs-129.fc2.com/n/i/y/niyamalog/20200307014416ca3.jpg
          https://blog-imgs-129.fc2.com/n/i/y/niyamalog/202003070144178bd.jpg
          https://blog-imgs-129.fc2.com/n/i/y/niyamalog/202003070144198e8.jpg
        ],
        media_files: [
          { file_size: 275_257 },
          { file_size: 416_830 },
          { file_size: 409_025 },
          { file_size: 630_256 },
          { file_size: 617_191 },
        ],
        page_url: "http://niyamalog.blog.fc2.com/blog-entry-4.html",
        profile_url: "http://niyamalog.blog.fc2.com",
        profile_urls: %w[http://niyamalog.blog.fc2.com],
        display_name: nil,
        username: "niyamalog",
        other_names: ["niyamalog", "おやま"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "僕のおまわりさん2巻　特典",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          僕のおまわりさん2巻発売からもうすぐ1年経つので公開可能の特典だけですがアップします。
          今回の特典の内容は僕おま2巻のドラマCDでも使用されております～(^.^)
          ドラマCDお持ちの方は併せて楽しんでいただければと思います

          "[image]":[http://niyamalog.blog.fc2.com/img/ani1.jpg/]

          "[image]":[http://niyamalog.blog.fc2.com/img/20200307014414a17.jpg/]
          アニメイト特典4Pリーフレット

          "[image]":[http://niyamalog.blog.fc2.com/img/20200307014416ca3.jpg/]

          "[image]":[http://niyamalog.blog.fc2.com/img/202003070144178bd.jpg/]
          とらのあな特典4Pリーフレット

          "[image]":[http://niyamalog.blog.fc2.com/img/202003070144198e8.jpg/]
          特約店用描きおろしペーパー

          ※印刷して転売するなどの行為はおやめください。
        EOS
      )
    end

    context "A blog post from a private blog" do
      strategy_should_work(
        "http://abk00.blog71.fc2.com/?no=3052",
        image_urls: [],
        page_url: "http://abk00.blog.fc2.com/blog-entry-3052.html",
        profile_url: "http://abk00.blog.fc2.com",
        profile_urls: %w[http://abk00.blog.fc2.com],
        display_name: nil,
        username: "abk00",
        other_names: ["abk00"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A deleted or nonexistent blog post" do
      strategy_should_work(
        "http://oekakigakusyuu.blog97.fc2.com/blog-entry-999999.html",
        image_urls: [],
        page_url: "http://oekakigakusyuu.blog.fc2.com/blog-entry-999999.html",
        profile_url: "http://oekakigakusyuu.blog.fc2.com",
        profile_urls: %w[http://oekakigakusyuu.blog.fc2.com],
        display_name: nil,
        username: "oekakigakusyuu",
        other_names: ["oekakigakusyuu"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A fc2web.com image" do
      strategy_should_work(
        "http://xkilikox.fc2web.com/image/haguruma00.jpg",
        image_urls: %w[http://xkilikox.fc2web.com/image/haguruma00.jpg],
        media_files: [{ file_size: 258_804 }],
        page_url: nil,
        profile_url: "http://xkilikox.fc2web.com",
        profile_urls: %w[http://xkilikox.fc2web.com],
        display_name: nil,
        username: "xkilikox",
        other_names: ["xkilikox"],
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A web.fc2.com image" do
      strategy_should_work(
        "http://wwwew.web.fc2.com/e/405.jpg",
        image_urls: %w[http://wwwew.web.fc2.com/e/405.jpg],
        media_files: [{ file_size: 97_526 }],
        page_url: nil,
        profile_url: "http://wwwew.web.fc2.com",
        profile_urls: %w[http://wwwew.web.fc2.com],
        display_name: nil,
        username: "wwwew",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end
  end
end
