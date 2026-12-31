require "test_helper"

module Source::Tests::URL
  class NijieUrlTest < ActiveSupport::TestCase
    context "Nijie URLs" do
      should be_image_url(
        "https://pic04.nijie.info/omata/4829_20161128012012.png",
        "https://pic01.nijie.info/nijie_picture/20120211210359.jpg",
        "https://pic03.nijie.info/nijie_picture/28310_20131101215959.jpg",
        "https://pic01.nijie.info/nijie_picture/diff/main/218856_0_236014_20170620101329.png ",
        "https://pic.nijie.net/07/nijie/17/95/728995/illust/0_0_403fdd541191110c_c25585.jpg",
        "https://pic.nijie.net/06/nijie/17/14/236014/illust/218856_1_7646cf57f6f1c695_f2ed81.png",
        "https://pic.nijie.net/03/nijie_picture/236014_20170620101426_0.png ",
        "https://pic.nijie.net/01/nijie_picture/diff/main/196201_20150201033106_0.jpg",
      )

      should be_page_url(
        "https://nijie.info/view.php?id=218856",
        "https://nijie.info/view_popup.php?id=218856",
        "https://www.nijie.info/view.php?id=218856",
        "https://sp.nijie.info/view.php?id=218856",
      )

      should be_profile_url(
        "https://nijie.info/members.php?id=236014",
        "https://nijie.info/members_illust.php?id=236014",
      )

      should be_bad_source(
        "https://nijie.info/jump.php?https%3A%2F%2Fwww.google.com",
      )

      should parse_url("https://pic01.nijie.info/nijie_picture/diff/main/218856_0_236014_20170620101329.png").into(
        page_url: "https://nijie.info/view.php?id=218856",
      )

      should parse_url("https://pic04.nijie.info/nijie_picture/diff/main/287736_161475_20181112032855_1.png").into(
        page_url: "https://nijie.info/view.php?id=287736",
      )

      should parse_url("http://pic02.nijie.info/nijie_picture/diff/main/0_23473_141_20120913002158.jpg").into(
        page_url: nil,
      )

      should parse_url("https://pic.nijie.net/06/nijie/17/14/236014/illust/218856_1_7646cf57f6f1c695_f2ed81.png").into(
        page_url: "https://nijie.info/view.php?id=218856",
        profile_url: "https://nijie.info/members.php?id=236014",
      )

      should parse_url("https://pic.nijie.net/07/nijie/17/95/728995/illust/0_0_403fdd541191110c_c25585.jpg").into(
        page_url: nil,
        profile_url: "https://nijie.info/members.php?id=728995",
      )

      should parse_url("http://pic.nijie.net/01/__rs_l120x120/dojin_main/dojin_sam/20120213044700コピー ～ 0011のコピー.jpg").into(image_url?: true, bad_link?: true, page_url: nil, full_image_url: "https://pic.nijie.net/01/dojin_main/dojin_sam/20120213044700コピー ～ 0011のコピー.jpg")
      should parse_url("https://nijie.info/view.php?id=167755").into(full_image_url: nil, extractor_class: Source::Extractor::Nijie)
      should parse_url("https://nijie.info/jump.php?https%3A%2F%2Fwww.google.com").into(extractor_class: Source::Extractor::URLShortener)
    end

    should parse_url("https://pic04.nijie.info/omata/4829_20161128012012.png").into(site_name: "Nijie")

    should parse_url("https://nijie.info/view.php?id=1%26x%3D1").into(work_id: nil)
    should parse_url("https://nijie.info/members.php?id=1%26x%3D1").into(user_id: nil)

    should parse_url("https://pic.nijie.net/01/nijie/17/95/728995/illust/foo").into(user_id: "728995", work_id: nil)
    should parse_url("https://pic.nijie.net/01/nijie_picture/foo").into(user_id: nil, work_id: nil)
    should parse_url("https://pic03.nijie.info/nijie_picture").into(user_id: nil, work_id: nil)
  end
end
