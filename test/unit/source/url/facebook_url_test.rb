require "test_helper"

module Source::Tests::URL
  class FacebookUrlTest < ActiveSupport::TestCase
    context "Facebook URLs" do
      should be_image_url(
        "https://scontent-sin1-1.xx.fbcdn.net/hphotos-xtp1/t31.0-8/11254493_576443445841777_7716273903390212288_o.jpg",
        "https://fbcdn-sphotos-h-a.akamaihd.net/hphotos-ak-xlp1/t31.0-8/s960x960/13173066_623015164516858_1844421675339995359_o.jpg",
        "https://scontent.ftpe8-4.fna.fbcdn.net/v/t39.30808-6/518501958_10223614231142758_8358352234092646693_n.jpg?_nc_cat=104&ccb=1-7&_nc_sid=127cfc",
        "https://scontent-tpe5-1.xx.fbcdn.net/v/t39.99422-6/790593448_964383086704538_769996339460679208_n.png?stp=dst-jpg_tt6",
      )

      should be_page_url(
        "https://www.facebook.com/photo?fbid=1362164640578443",
        "https://www.facebook.com/reel/373226486954887/",
        "https://www.facebook.com/100045011383201/posts/845746695605598",
        "https://www.facebook.com/DateALiveFC/photos/rpp.142604822590116/776432789207313/",
        "https://www.facebook.com/jeffvictorart/photos/evolutio-ween-continues-with-a-new-entry-the-evolution-of-frankensteins-creature/2259697170769575/?locale=es_LA",
        "https://www.facebook.com/ludo.lullabi/photos/10237270939575264/",
      )

      should be_profile_url(
        "https://www.facebook.com/profile.php?id=100007366415557&name=xhp_nt__fblite__profile__tab_bar",
        "https://www.facebook.com/sinyu.tang.9",
        "https://www.facebook.com/sinyu.tang.9/photos",
        "https://fb.com/sinyu.tang.9",
      )

      should be_secondary_url(
        "https://www.facebook.com/profile.php?id=100007366415557",
      )

      should_not be_secondary_url(
        "https://www.facebook.com/sinyu.tang.9",
        "https://fb.com/sinyu.tang.9",
      )

      should parse_url("https://www.facebook.com/groups/AnatomyandAction/permalink/2647641035431143/?mibextid=Nif5oz").into(bad_source?: nil)

      should parse_url("https://scontent-sin1-1.xx.fbcdn.net/hphotos-xtp1/t31.0-8/11254493_576443445841777_7716273903390212288_o.jpg").into(
        page_url: "https://www.facebook.com/photo?fbid=576443445841777",
      )

      should parse_url("https://scontent.fmnl9-2.fna.fbcdn.net/v/t1.6435-9/196345051_961754654392125_8855002558147907833_n.jpg").into(
        page_url: "https://www.facebook.com/photo?fbid=961754654392125",
      )

      should parse_url("https://scontent.fmnl13-1.fna.fbcdn.net/v/t31.18172-8/22861751_1362164640578443_432921612329393062_o.jpg").into(
        page_url: "https://www.facebook.com/photo?fbid=1362164640578443",
      )

      should parse_url("https://scontent.fotp3-1.fna.fbcdn.net/t31.0-8/12496374_886144171484481_7650538549423618978_o.jpg").into(
        page_url: "https://www.facebook.com/photo?fbid=886144171484481",
      )

      should parse_url("http://photos-a.ak.fbcdn.net/hphotos-ak-snc1/hs255.snc1/10220_134587264804_134586819804_2480360_2615932_n.jpg").into(
        page_url: "https://www.facebook.com/photo?fbid=134587264804",
      )

      should parse_url("https://scontent.ftpe8-4.fna.fbcdn.net/v/t39.30808-6/518501958_10223614231142758_8358352234092646693_n.jpg?_nc_cat=104&ccb=1-7&_nc_sid=127cfc").into(
        page_url: nil,
      )

      should parse_url("https://scontent-tpe5-1.xx.fbcdn.net/v/t39.99422-6/790593448_964383086704538_769996339460679208_n.png?stp=dst-jpg_tt6").into(
        page_url: nil,
      )

      should parse_url("https://scontent.fthd2-1.fna.fbcdn.net/v/t1.15752-9/494819418_590984000233148_3167771231211646448_n.png?_nc_cat=105&ccb=1-7&_nc_sid=9f807c").into(
        page_url: nil,
      )

      should parse_url("https://fbcdn-sphotos-h-a.akamaihd.net/hphotos-ak-xlp1/t31.0-8/s960x960/13173066_623015164516858_1844421675339995359_o.jpg").into(
        page_url: "https://www.facebook.com/photo?fbid=623015164516858",
      )

      should parse_url("https://www.facebook.com/DateALiveFC/photos/rpp.142604822590116/776432789207313/").into(
        page_url: "https://www.facebook.com/photo?fbid=776432789207313",
        profile_url: "https://www.facebook.com/DateALiveFC",
      )

      should parse_url("https://www.facebook.com/jeffvictorart/photos/evolutio-ween-continues-with-a-new-entry-the-evolution-of-frankensteins-creature/2259697170769575/?locale=es_LA").into(
        page_url: "https://www.facebook.com/photo?fbid=2259697170769575",
        profile_url: "https://www.facebook.com/jeffvictorart",
      )

      should parse_url("https://www.facebook.com/ludo.lullabi/photos/10237270939575264/").into(
        page_url: "https://www.facebook.com/photo?fbid=10237270939575264",
        profile_url: "https://www.facebook.com/ludo.lullabi",
      )

      should parse_url("https://www.facebook.com/profile.php?id=100007366415557&name=xhp_nt__fblite__profile__tab_bar").into(
        profile_url: "https://www.facebook.com/profile.php?id=100007366415557",
      )

      should parse_url("https://www.facebook.com/profile/100007366415557").into(
        profile_url: "https://www.facebook.com/profile.php?id=100007366415557",
      )

      should parse_url("https://www.facebook.com/p/Chocotoffys-61550637164305/").into(
        profile_url: "https://www.facebook.com/profile.php?id=61550637164305",
      )

      should parse_url("https://www.facebook.com/people/Abandir/61565499492869/").into(
        profile_url: "https://www.facebook.com/profile.php?id=61565499492869",
      )

      should parse_url("https://www.facebook.com/buttersugoi2.0/posts/pfbid052HT8bQg1QzN4V8s7wouB6DEEnP9DudwpuGPtoqgUAg9WC7Ug2Z94gYXtB2S37oBl").into(
        profile_url: "https://www.facebook.com/buttersugoi2.0",
      )

      should parse_url("https://www.facebook.com/sinyu.tang.9").into(
        profile_url: "https://www.facebook.com/sinyu.tang.9",
      )

      should parse_url("https://www.facebook.com/sinyu.tang.9/about").into(
        profile_url: "https://www.facebook.com/sinyu.tang.9",
      )

      should parse_url("https://www.fb.com/sinyu.tang.9").into(
        profile_url: "https://www.facebook.com/sinyu.tang.9",
      )

      should parse_url("https://scontent.fsgn5-9.fna.fbcdn.net/v/t39.30808-6/309323819_508092881325063_3405094124539311476_n.jpg").into(image_url?: true, bad_link?: nil)
    end

    should parse_url("https://scontent-sin1-1.xx.fbcdn.net/hphotos-xtp1/t31.0-8/11254493_576443445841777_7716273903390212288_o.jpg").into(site_name: "Facebook")

    should parse_url("https://www.facebook.com/photo?fbid=1%26set%3Da.2").into(page_url: nil)
    should parse_url("https://www.facebook.com/profile.php?id=abc%23x").into(profile_url: nil)
    should parse_url("https://www.facebook.com/home.php", "https://www.facebook.com/login").into(profile_url: nil)
    should parse_url("https://www.facebook.com/hashtag/foo").into(profile_url: nil)

    should parse_url("https://www.facebook.com/profile.php?id=%FF").into(profile_url: nil)
  end
end
