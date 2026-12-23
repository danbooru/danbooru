require "test_helper"

module Source::Tests::Extractor
  class FanboxExtractorTest < ActiveSupport::ExtractorTestCase
    context "A free Pixiv Fanbox post" do
      strategy_should_work(
        "https://yanmi0308.fanbox.cc/posts/1141325",
        image_urls: %w[
          https://downloads.fanbox.cc/images/post/1141325/q7GaJ0A9J5Uz8kvEAUizHJoN.png
          https://downloads.fanbox.cc/images/post/1141325/LMJz0sAig5h9D3rPZGCEGniZ.png
          https://downloads.fanbox.cc/images/post/1141325/dRSz380Uf3N8s4pT2ADEXBco.png
          https://downloads.fanbox.cc/images/post/1141325/h48L2mbm39qqNUB1abLAvzvg.png
        ],
        artist_commentary_title: "栗山やんみ（デザイン）",
        dtext_artist_commentary_title: "栗山やんみ（デザイン）",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          ˗ˋˏ Special Thanks ˎˊ˗ (敬称略)

          🎨キャラクターデザイン
          特急みかん https://twitter.com/tokkyuumikan

          🤖3Dモデリング
          （仮） https://twitter.com/Admiral_TMP

          ⚙プログラミング
          神無月ユズカ https://twitter.com/Kannaduki_Yzk

          🎧OP・EDミュージック
          卓球少年 https://twitter.com/takkyuu_s

          📻BGM
          C https://twitter.com/nica2c

          🖌ロゴデザイン
          てづかもり https://twitter.com/tezkamori

          🎨SDキャラクター
          AZU。 https://twitter.com/tokitou_aaa
        EOS
        page_url: "https://yanmi0308.fanbox.cc/posts/1141325",
        profile_url: "https://yanmi0308.fanbox.cc",
        profile_urls: %w[https://yanmi0308.fanbox.cc],
        display_name: "栗山やんみ",
        username: "yanmi0308",
        published_at: nil,
        updated_at: nil,
        media_files: [
          { file_size: 431_225 },
          { file_size: 753_048 },
          { file_size: 589_327 },
          { file_size: 178_739 },
        ],
        tags: [
          ["栗山やんみ", "https://fanbox.cc/tags/栗山やんみ"], ["VTuber", "https://fanbox.cc/tags/VTuber"], ["三面図", "https://fanbox.cc/tags/三面図"],
          ["イラスト", "https://fanbox.cc/tags/イラスト"], ["ロゴデザイン", "https://fanbox.cc/tags/ロゴデザイン"], ["モデリング", "https://fanbox.cc/tags/モデリング"],
        ],
      )
    end

    context "A free Pixiv Fanbox post with embedded pics" do
      strategy_should_work(
        "https://chanxco.fanbox.cc/posts/209386",
        image_urls: %w[
          https://downloads.fanbox.cc/images/post/209386/Q8rZ0iMHpcmJDACEzNGjTj9E.jpeg
          https://downloads.fanbox.cc/images/post/209386/8dRNHXkFqAwSt31W2Bg8fSdL.jpeg
          https://downloads.fanbox.cc/images/post/209386/AGGWF0JxytFcNL2ybPKBaqp7.jpeg
        ],
        artist_commentary_title: "水着BBちゃん＋アラフィフ＋ライダーさん",
        dtext_artist_commentary_title: "水着BBちゃん＋アラフィフ＋ライダーさん",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          今週のらくがきまとめ

          "[image]":[https://downloads.fanbox.cc/images/post/209386/Q8rZ0iMHpcmJDACEzNGjTj9E.jpeg]

          水着BBちゃん
          第一再臨もなかなかセクシー

          "[image]":[https://downloads.fanbox.cc/images/post/209386/8dRNHXkFqAwSt31W2Bg8fSdL.jpeg]

          アラフィフ
          男キャラも描いていこうと練習中
          新宿での軽いキャラも好き

          "[image]":[https://downloads.fanbox.cc/images/post/209386/AGGWF0JxytFcNL2ybPKBaqp7.jpeg]

          ライダーさん
          つい眼鏡も描いてしまう

          ＃FGO
        EOS
        page_url: "https://chanxco.fanbox.cc/posts/209386",
        profile_url: "https://chanxco.fanbox.cc",
        profile_urls: %w[https://chanxco.fanbox.cc],
        display_name: "CHANxCO",
        username: "chanxco",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["らくがき", "https://fanbox.cc/tags/らくがき"],
          ["FGO", "https://fanbox.cc/tags/FGO"],
        ],
        media_files: [
          { file_size: 245_678 },
          { file_size: 320_056 },
          { file_size: 666_681 },
        ],
      )
    end

    context "A Pixiv Fanbox sample" do
      strategy_should_work(
        "https://downloads.fanbox.cc/images/post/209386/w/1200/8dRNHXkFqAwSt31W2Bg8fSdL.jpeg",
        image_urls: ["https://downloads.fanbox.cc/images/post/209386/8dRNHXkFqAwSt31W2Bg8fSdL.jpeg"],
        artist_commentary_title: "水着BBちゃん＋アラフィフ＋ライダーさん",
        dtext_artist_commentary_title: "水着BBちゃん＋アラフィフ＋ライダーさん",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          今週のらくがきまとめ

          "[image]":[https://downloads.fanbox.cc/images/post/209386/Q8rZ0iMHpcmJDACEzNGjTj9E.jpeg]

          水着BBちゃん
          第一再臨もなかなかセクシー

          "[image]":[https://downloads.fanbox.cc/images/post/209386/8dRNHXkFqAwSt31W2Bg8fSdL.jpeg]

          アラフィフ
          男キャラも描いていこうと練習中
          新宿での軽いキャラも好き

          "[image]":[https://downloads.fanbox.cc/images/post/209386/AGGWF0JxytFcNL2ybPKBaqp7.jpeg]

          ライダーさん
          つい眼鏡も描いてしまう

          ＃FGO
        EOS
        page_url: "https://chanxco.fanbox.cc/posts/209386",
        profile_url: "https://chanxco.fanbox.cc",
        profile_urls: %w[https://chanxco.fanbox.cc],
        media_files: [{ file_size: 320_056 }],
        display_name: "CHANxCO",
        username: "chanxco",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["らくがき", "https://fanbox.cc/tags/らくがき"],
          ["FGO", "https://fanbox.cc/tags/FGO"],
        ],
      )
    end

    context "An age-restricted Fanbox post" do
      strategy_should_work(
        "https://mfr.fanbox.cc/posts/1306390",
        image_urls: ["https://downloads.fanbox.cc/images/post/1306390/VOXblkyvltL5fRhMoR7RdSkk.png"],
        media_files: [{ file_size: 1_032_004 }],
        page_url: "https://mfr.fanbox.cc/posts/1306390",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          これからセックスしまーす♪と言ってるシーン(･ω･｀)

          "[image]":[https://downloads.fanbox.cc/images/post/1306390/VOXblkyvltL5fRhMoR7RdSkk.png]

          ※海苔強化して再アップしました( 'A`;)
        EOS
        profile_url: "https://mfr.fanbox.cc",
        profile_urls: %w[https://mfr.fanbox.cc],
        display_name: "もふりる",
        username: "mfr",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "夏ちんちん",
      )
    end

    context "A fanbox post with multiple videos attached as files" do
      strategy_should_work(
        "https://gomeifuku.fanbox.cc/posts/3975317",
        image_urls: [
          "https://downloads.fanbox.cc/files/post/3975317/eatOUYGtAR2jESVVWkeK57px.mp4",
          "https://downloads.fanbox.cc/files/post/3975317/hbydNywJEmIlUeL5lTQfQjJi.mp4",
        ],
        media_files: [
          { file_size: 50_764_728 },
          { file_size: 50_623_307 },
        ],
        page_url: "https://gomeifuku.fanbox.cc/posts/3975317",
        profile_url: "https://gomeifuku.fanbox.cc",
        profile_urls: %w[https://gomeifuku.fanbox.cc],
        display_name: "懈怠の心",
        username: "gomeifuku",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "【skeb】外来韋編レミリアの動画",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "skeb_レミリア.zip":[https://downloads.fanbox.cc/files/post/3975317/hyrSAyAuSqrwTRYMj0VKHagP.zip]

          "skeb_レミリア.mp4":[https://downloads.fanbox.cc/files/post/3975317/hbydNywJEmIlUeL5lTQfQjJi.mp4]

          "skeb_レミリアwithフランちゃん.mp4":[https://downloads.fanbox.cc/files/post/3975317/eatOUYGtAR2jESVVWkeK57px.mp4]
        EOS
      )
    end

    context "A fanbox post with a single embedded video" do
      strategy_should_work(
        "https://hisha.fanbox.cc/posts/7268460",
        image_urls: %w[https://downloads.fanbox.cc/files/post/7268460/33CriopgBCfntPh4CQIupnFo.mp4],
        media_files: [{ file_size: 12_112_390 }],
        page_url: "https://hisha.fanbox.cc/posts/7268460",
        profile_url: "https://hisha.fanbox.cc",
        profile_urls: %w[https://hisha.fanbox.cc],
        display_name: "飛者",
        username: "hisha",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["タイムラプス", "https://fanbox.cc/tags/タイムラプス"],
          ["全体公開", "https://fanbox.cc/tags/全体公開"],
        ],
        dtext_artist_commentary_title: "さとり タイムラプス",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          あけましておめでとうございます～
          今年もぼちぼち頑張っていきますよー

          "231222.mp4":[https://downloads.fanbox.cc/files/post/7268460/33CriopgBCfntPh4CQIupnFo.mp4]
        EOS
      )
    end

    context "A cover image" do
      strategy_should_work(
        "https://pixiv.pximg.net/c/1620x580_90_a2_g5/fanbox/public/images/creator/23800170/cover/bT4hCcuzXuoh2JWQbBXINlVV.jpeg",
        image_urls: %w[https://pixiv.pximg.net/fanbox/public/images/creator/23800170/cover/bT4hCcuzXuoh2JWQbBXINlVV.jpeg],
        media_files: [{ file_size: 747_660 }],
        page_url: "https://hisha.fanbox.cc",
        profile_url: "https://hisha.fanbox.cc",
        profile_urls: %w[https://hisha.fanbox.cc],
        display_name: "飛者",
        username: "hisha",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A post in the old pixiv format" do
      strategy_should_work(
        "https://www.pixiv.net/fanbox/creator/1539728/post/319269",
        image_urls: %w[https://downloads.fanbox.cc/images/post/319269/4NB24h1Zde4wjspQiw8Y1HGm.jpeg],
        media_files: [{ file_size: 2_023_770 }],
        page_url: "https://intokuinfo.fanbox.cc/posts/319269",
        profile_url: "https://intokuinfo.fanbox.cc",
        profile_urls: %w[https://intokuinfo.fanbox.cc],
        display_name: "遠藤弘土",
        username: "intokuinfo",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "【みんな向け】落書きその２　ドラクエ１１のベロニカ　支援者向け高解像度版（横1920 縦1080）",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          間が空いちゃって済みません！商業の方、無事に終わりまして、シュクラの方を詰めてました。
          すげーわかりやすくいうと、余剰なエッチな気をある地区に集めて、それを男たちに憑依させてエッチして解消するのがシュノン
          みたいな感じです！明日からはモノクロでチマチマあげられると思います！コーランも合わせて薦めます！

          明日から挽回したいと思いますので、明日も更新する感じでオナシャス！
        EOS
      )
    end

    context "A dead profile picture in the old pixiv format" do
      strategy_should_work(
        "https://pixiv.pximg.net/c/400x400_90_a2_g5/fanbox/public/images/creator/29999491/profile/Ew6fOhLGPvmUcwU6FyH8JAMX.jpeg",
        image_urls: %w[https://pixiv.pximg.net/c/400x400_90_a2_g5/fanbox/public/images/creator/29999491/profile/Ew6fOhLGPvmUcwU6FyH8JAMX.jpeg], # 404
        page_url: "https://verdey1104.fanbox.cc",
        profile_url: "https://verdey1104.fanbox.cc",
        profile_urls: %w[https://verdey1104.fanbox.cc],
        display_name: "Verdey",
        username: "verdey1104",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    # These posts are still accessible in the API even though the HTML returns an error.
    context "An 'access is restricted for this user' Fanbox post" do
      strategy_should_work(
        "https://eclipsehake.fanbox.cc/posts/4246830",
        page_url: "https://eclipsehake.fanbox.cc/posts/4246830",
        profile_url: "https://eclipsehake.fanbox.cc",
        profile_urls: %w[https://eclipsehake.fanbox.cc],
        image_urls: ["https://downloads.fanbox.cc/images/post/4246830/XUW76l3mT1yxkjbMTVeMow4w.jpeg"],
        media_files: [{ file_size: 310_328 }],
        display_name: "北白 中三",
        username: "eclipsehake",
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: "シアリュ―",
        dtext_artist_commentary_title: "シアリュ―",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          🐉👻♂

          臆病な性格 / 物音に敏感

          175cm 享年20歳

          旅パ会社の期待の新人。享年20歳(推定)のアンデッド。生前の記憶が殆ど無く彷徨っていた所をスカウトされ就職。霊符で式神的なモノを呼び出して戦う。お人好しで頼まれ事は断れないタイプ。
        EOS
        tags: [
          ["shieldPKG", "https://fanbox.cc/tags/shieldPKG"],
          ["ポケモン擬人化", "https://fanbox.cc/tags/ポケモン擬人化"],
          ["擬人化", "https://fanbox.cc/tags/擬人化"],
          ["ポケモン", "https://fanbox.cc/tags/ポケモン"],
          ["ポケ擬", "https://fanbox.cc/tags/ポケ擬"],
        ],
      )
    end

    context "A Fanbox post with previously missing imageIds" do
      strategy_should_work(
        "https://www.fanbox.cc/@asdkd123/posts/10274875",
        image_urls: %w[https://downloads.fanbox.cc/images/post/10274875/kvTBhV0kxabbEYCTijx0BpOz.png],
        media_files: [{ file_size: 12_053_977 }],
        page_url: "https://asdkd123.fanbox.cc/posts/10274875",
        profile_url: "https://asdkd123.fanbox.cc",
        profile_urls: %w[https://asdkd123.fanbox.cc],
        display_name: "asdkd123",
        username: "asdkd123",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["Uma", "https://fanbox.cc/tags/Uma"],
          ["全体公開", "https://fanbox.cc/tags/全体公開"],
        ],
        dtext_artist_commentary_title: "ファル子〇ー2025.7.24",
        dtext_artist_commentary_desc: %{"[image]":[https://downloads.fanbox.cc/images/post/10274875/kvTBhV0kxabbEYCTijx0BpOz.png]},
      )
    end

    context "A Fanbox post with links, headers, and URL embeds" do
      strategy_should_work(
        "https://maguro8989.fanbox.cc/posts/10485521",
        image_urls: %w[
          https://downloads.fanbox.cc/images/post/10485521/D8ZHxsJ24HPJFY15eTVGYnLh.png
          https://downloads.fanbox.cc/images/post/10485521/TmY9J7npmMNfcFMLXsIImrfd.png
          https://downloads.fanbox.cc/images/post/10485521/Pqv8lBjgPoZJjapri95Wi8Qj.png
          https://downloads.fanbox.cc/images/post/10485521/MaWQRbrcB7G5uhTucJj432DL.png
          https://downloads.fanbox.cc/images/post/10485521/XK02v8bsXyX0PefbTEiH9Vj3.png
          https://downloads.fanbox.cc/images/post/10485521/PPUwQB9Ux2Hf0YbNE9kTcBZ1.png
          https://downloads.fanbox.cc/images/post/10485521/SxpGf7spwRYGZMvyPDJUc2pX.png
          https://downloads.fanbox.cc/images/post/10485521/zaBv30W5jWqhgRTEEvnDIQnF.png
          https://downloads.fanbox.cc/images/post/10485521/EfHLAycBrDZuF4s8eW3Oqcmm.png
        ],
        media_files: [
          { file_size: 2_509_097 },
          { file_size: 2_783_346 },
          { file_size: 291_073 },
          { file_size: 1_607_432 },
          { file_size: 1_609_785 },
          { file_size: 1_746_698 },
          { file_size: 1_741_060 },
          { file_size: 1_398_375 },
          { file_size: 1_394_229 },
        ],
        page_url: "https://maguro8989.fanbox.cc/posts/10485521",
        profile_url: "https://maguro8989.fanbox.cc",
        profile_urls: %w[https://maguro8989.fanbox.cc],
        display_name: "びんちょうまぐろ",
        username: "maguro8989",
        published_at: nil,
        updated_at: nil,
        tags: [
          ["MVイラスト", "https://fanbox.cc/tags/MVイラスト"],
        ],
        dtext_artist_commentary_title: "『ラピスラズリ』MVアートワーク",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          <https://embed.nicovideo.jp/watch/sm45323747?autoplay=0>

          📺youtube:<https://www.youtube.com/watch?v=SyCURJDGzNM>
          歌唱：双葉湊音ちゃん
          作詞・作曲・動画："CUE":[https://twitter.com/CUE1201]さま
          📺ニコニコ"マイリスト":[https://www.nicovideo.jp/user/1362815/mylist/75082623?rf=nvpc&rp=watch&ra=video_detail]

          貴重な機会にお声掛けいただき、CUEさまの新曲『ラピスラズリ/双葉湊音』の
          MVイラストを担当させていただきました！
          夏にぴったりの、爽快感あふれる青春ロックで、
          湊音ちゃんの澄んだ中にも芯のある歌声ととてもマッチした素敵な楽曲です。
          まだのかたには是非ともお聞きいただきたい1曲です…！

          イラスト制作では、デモ音源を聞かせていただいた時に、
          こんなイラストが描きたい！というのがぶわーーっと思い浮かんでしまい、
          CUEさんにあれこれとご提案させていただいて、
          たくさんイラストを描かせていただきました…！
          （好き放題描かせてくださったCUEさまには本当に感謝です🙏💦）

          素敵な楽曲のMVに使用される大切なイラスト、
          今回も心をこめて描かせていただきました。
          公開許可をいただきましたので、下記に載せさせていただきます！
          よろしければＭＶとあわせて、ご覧いただけると嬉しいです✨

          h2. 描かせていただいたイラスト

          ▼空までいれた、縦長のイラスト

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/D8ZHxsJ24HPJFY15eTVGYnLh.png]

          ▼盛り上がりに合わせた効果プラスバージョン

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/TmY9J7npmMNfcFMLXsIImrfd.png]

          ▼湊音ちゃんの表情差分

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/Pqv8lBjgPoZJjapri95Wi8Qj.png]

          ▼校舎の廊下にいる湊音ちゃん（表情2パターン）

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/MaWQRbrcB7G5uhTucJj432DL.png]

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/XK02v8bsXyX0PefbTEiH9Vj3.png]

          ▼空を見上げる湊音ちゃん（表情・背景2パターン）

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/PPUwQB9Ux2Hf0YbNE9kTcBZ1.png]

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/SxpGf7spwRYGZMvyPDJUc2pX.png]

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/zaBv30W5jWqhgRTEEvnDIQnF.png]

          "[image]":[https://downloads.fanbox.cc/images/post/10485521/EfHLAycBrDZuF4s8eW3Oqcmm.png]

          以上です！

          楽曲の爽快感・清涼感に合わせて、青色が綺麗に見えるような配色や色味の調整を
          がんばりました。青春の青です✨

          『ラピスラズリ』、歌詞も本当に素敵なんですよ～！
          語彙力と表現力がないのでうまく説明できないのがはがゆい～～！
          是非動画で着目してお聞きください…！
          大好きな曲なので、これからも繰り返し、
          たくさん聞かせていただこうと思っています💪🐟💪

          CUEさまには、以前こちらのMVイラストもご依頼いただいています。
          CUEさま、素敵な曲を作られる方ですので是非合わせてお聞きください～！

          <https://embed.nicovideo.jp/watch/sm44674662?autoplay=0>

          <https://embed.nicovideo.jp/watch/sm43433872?autoplay=0>

          <https://embed.nicovideo.jp/watch/sm43003266?autoplay=0>

          長くなりましたが、最後までお読みくださりありがとうございました🐟

          🐟びんちょうまぐろ🐟

          ---------------------------------
          💡ご依頼については、商用・非商用、個人・企業問わず受け付けておりますので、
          何かお役にたてることがありましたらお気軽にご相談いただけると嬉しいです。
          📩maguro-mgmg@outlook.jp または X のDMまで
          ----------------------------------
        EOS
      )
    end

    context "A Fanbox post with bold text, links, and embeds" do
      strategy_should_work(
        "https://official.fanbox.cc/posts/182757",
        image_urls: %w[
          https://downloads.fanbox.cc/images/post/182757/gMmgB3DjuoOEVZ4gKoe4DJ84.png
          https://downloads.fanbox.cc/images/post/182757/gPqTdmysDG7ZB7HeUFPC21KU.jpeg
          https://downloads.fanbox.cc/images/post/182757/kxvOXOuV7McDJRMOOQwAVyGe.jpeg
          https://downloads.fanbox.cc/images/post/182757/nuUSVVRBQtX8PbM0EZfsxm10.jpeg
          https://downloads.fanbox.cc/images/post/182757/FoIfvG0HherxG674FGIljOls.jpeg
        ],
        media_files: [
          { file_size: 626_928 },
          { file_size: 65_164 },
          { file_size: 58_872 },
          { file_size: 55_388 },
          { file_size: 47_180 },
        ],
        page_url: "https://official.fanbox.cc/posts/182757",
        profile_url: "https://official.fanbox.cc",
        profile_urls: %w[https://official.fanbox.cc],
        display_name: "pixivFANBOX公式",
        username: "official",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "投稿形式に新たに「ブログ」を追加しました",
        dtext_artist_commentary_desc: <<~EOS.chomp,
          "[image]":[https://downloads.fanbox.cc/images/post/182757/gMmgB3DjuoOEVZ4gKoe4DJ84.png]

          さまざまな表現に対応した投稿形式[b]「ブログ」[/b]を新たに追加しました。

          これまでFANBOXで投稿を行う際、

          ・画像
          ・ファイル
          ・テキスト
          ・音楽・動画

          以上の4つの投稿形式からしか選ぶことができず、投稿内で表現できることも限られていました。

          ブログ形式を用いれば上記4つでできることを全てカバーでき、なおかつ他の形式ではできない表現も可能になります。

          [b]【ブログ形式の投稿でできること】[/b]

          [b]1. 文中での画像、ファイルの挿入[/b]

          "[image]":[https://downloads.fanbox.cc/images/post/182757/gPqTdmysDG7ZB7HeUFPC21KU.jpeg]

          これまでの投稿形式ではできなかった、文中での画像、ファイルの挿入が可能です。
          また、画像とファイル、動画・音楽といった形式を問わず、同じ投稿内にそれぞれを好きな場所に挿入することができます。

          "ブログ投稿のお試しはこちら":[https://www.pixiv.net/fanbox/manage/post]

          [b]2. 太字の設定[/b]

          "[image]":[https://downloads.fanbox.cc/images/post/182757/kxvOXOuV7McDJRMOOQwAVyGe.jpeg]

          投稿内のテキストを自由に太字へ変更することができます。
          [b]テキストの一部を強調して伝えたい場合[/b]にご利用いただけます。

          [b]3. ツイートやYouTube動画の埋め込み[/b]

          投稿内にツイートやYouTube動画を埋め込むことができます。

          <https://twitter.com/i/status/1057205004723834880>

          現在は下記サービスの埋め込みに対応しております。
          ・Twitter
          ・YouTube
          ・SoundCloud
          ・Vimeo
          ・Pawoo Music
          ・Googleフォーム

          "[image]":[https://downloads.fanbox.cc/images/post/182757/nuUSVVRBQtX8PbM0EZfsxm10.jpeg]

          ご利用の際は投稿画面に表示される「＋」マークをクリックし、「埋め込み」を選んで出てくる入力欄にURLを入力してください。

          [b]4. リンクの設定[/b]

          "[image]":[https://downloads.fanbox.cc/images/post/182757/FoIfvG0HherxG674FGIljOls.jpeg]

          文中のテキストにリンクを設定することができます。
          外部のサイトへ誘導したい場合にご活用いただけます。

          例: pixivFANBOX公式ツイッターは"こちら":[https://twitter.com/pixivFANBOX]
          ※フォローまだの方はぜひフォローお願いします！

          [b]【ブログ投稿をご利用の際の注意点】[/b]

          [b]1. 投稿を作り込むことより重要なのは継続すること[/b]
          投稿内でできる表現の幅が広がったことで、投稿の内容をよりリッチに作り込むことができるようになりました。

          ですが、[b]もっとも重要なことは自分のペースで投稿し続けること[/b]です。
          作り込むことに労力を奪われて更新がおろそかになるのであれば、簡単な投稿でもいいので定期的に更新することを目指しましょう。

          [b]2. より広く見てもらうなら全体公開に[/b]
          投稿する以上はより多くの人に自分のFANBOXを知ってもらい、投稿を見てもらうことが大切です。
          投稿の公開範囲は自由に選択できますので、全ての投稿を支援者限定で公開するのではなく、時には全体公開にして支援者になるきっかけを作るのもおすすめです。

          "ブログ投稿のお試しはこちら":[https://www.pixiv.net/fanbox/manage/post]

          引き続きFANBOXをよろしくお願いいたします。
        EOS
      )
    end

    context "A full image URL without a referer" do
      strategy_should_work(
        "https://downloads.fanbox.cc/images/post/39714/JvjJal8v1yLgc5DPyEI05YpT.png",
        image_urls: ["https://downloads.fanbox.cc/images/post/39714/JvjJal8v1yLgc5DPyEI05YpT.png"],
        page_url: "https://www.fanbox.cc/manage/posts/39714",
        profile_url: nil,
        profile_urls: [],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A profile URL in the old pixiv format" do
      strategy_should_work(
        "https://www.pixiv.net/fanbox/creator/1566167",
        image_urls: [],
        page_url: nil,
        # Artists are looked up by the profile URL as given, so checking `profile_url` here wouldn't find this one.
        profile_urls: ["https://omu001.fanbox.cc"],
        display_name: "むっしゅ",
        username: "omu001",
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A nonexistent profile URL in the old pixiv format" do
      strategy_should_work(
        "https://www.pixiv.net/fanbox/creator/999999999",
        image_urls: [],
        page_url: nil,
        profile_url: "https://www.pixiv.net/fanbox/creator/999999999",
        profile_urls: ["https://www.pixiv.net/fanbox/creator/999999999"],
        display_name: nil,
        username: nil,
        published_at: nil,
        updated_at: nil,
        tags: [],
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
      )
    end

    context "A deleted Fanbox post" do
      strategy_should_work(
        "https://wakura081.fanbox.cc/posts/4923490",
        page_url: "https://wakura081.fanbox.cc/posts/4923490",
        profile_url: "https://wakura081.fanbox.cc",
        profile_urls: %w[https://wakura081.fanbox.cc],
        image_urls: [],
        display_name: "わくら",
        username: "wakura081",
        published_at: nil,
        updated_at: nil,
        artist_commentary_title: nil,
        artist_commentary_desc: nil,
        dtext_artist_commentary_title: "",
        dtext_artist_commentary_desc: "",
        tags: [],
      )
    end
  end
end
