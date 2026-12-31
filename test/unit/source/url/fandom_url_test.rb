require "test_helper"

module Source::Tests::URL
  class FandomUrlTest < ActiveSupport::TestCase
    context "Fandom URLs" do
      should be_image_url(
        "https://vignette.wikia.nocookie.net/valkyriecrusade/images/c/c5/Crimson_Hatsune_H.png/revision/latest?cb=20180702031954",
        "https://static.wikia.nocookie.net/74a9f058-f816-4856-8aad-c398aa8a4c81/thumbnail/width/400/height/400",
        "https://static.wikia.nocookie.net/74a9f058-f816-4856-8aad-c398aa8a4c81",
        "http://images.wikia.com/typemoon/images/8/80/Joan_i.png",
        "http://images1.wikia.com/disgaea/en/images/1/15/DD2_Publicity_02.jpg",
      )

      should be_page_url(
        "https://typemoon.fandom.com/wiki/Gallery?file=Caster_Extra_Takeuchi_design_1.png",
        "https://typemoon.fandom.com/wiki/Tamamo-no-Mae?file=Caster_Extra_Takeuchi_design_1.png",
        "https://typemoon.fandom.com/wiki/User:Lemostr00",
        "https://typemoon.fandom.com/wiki/File:Memories_of_Trifas.png",
        "https://typemoon.fandom.com/Gallery?file=Caster_Extra_Takeuchi_design_1.png",
        "https://typemoon.fandom.com/User:Lemostr00",
        "https://typemoon.fandom.com/File:Memories_of_Trifas.png",
        "https://genshin-impact.fandom.com/wiki/Ningguang/Gallery",
        "https://genshin-impact.fandom.com/Ningguang/Gallery",
        "https://genshin-impact.fandom.com/ja/wiki/凝光/ギャラリー",
        "https://genshin-impact.fandom.com/ja/凝光/ギャラリー",
        "http://typemoon.wikia.com/wiki/File:Memories_of_Trifas.png",
        "http://typemoon.wikia.com/wiki/Tamamo-no-Mae?file=Caster_Extra_Takeuchi_design_1.png",
        "http://fr.typemoon.wikia.com/wiki/File:Aozaki_Aoko_Blue.png",
        "http://kancolle.wikia.com/wiki/Isokaze/Gallery",
      )

      should be_profile_url(
        "https://typemoon.fandom.com",
        "https://genshin-impact.fandom.com/pt-br",
        "http://monstergirlencyclopedia.wikia.com",
        "http://fr.typemoon.wikia.com",
      )

      should be_bad_source(
        "https://typemoon.fandom.com",
        "https://typemoon.fandom.com/wiki/User:Lemostr00",
        "https://typemoon.fandom.com/f/p/4400000000000077950",
        "https://genshin-impact.fandom.com/wiki/Ningguang/Gallery",
        "http://monstergirlencyclopedia.wikia.com",
        "http://kancolle.wikia.com/wiki/Isokaze/Gallery",
      )

      should_not be_bad_source(
        "https://vignette.wikia.nocookie.net/valkyriecrusade/images/c/c5/Crimson_Hatsune_H.png/revision/latest?cb=20180702031954",
        "https://typemoon.fandom.com/wiki/Tamamo-no-Mae?file=Caster_Extra_Takeuchi_design_1.png",
        "https://typemoon.fandom.com/wiki/File:Memories_of_Trifas.png",
        "http://images.wikia.com/typemoon/images/8/80/Joan_i.png",
        "http://typemoon.wikia.com/wiki/File:Memories_of_Trifas.png",
        "http://typemoon.wikia.com/wiki/Tamamo-no-Mae?file=Caster_Extra_Takeuchi_design_1.png",
        "http://fr.typemoon.wikia.com/wiki/File:Aozaki_Aoko_Blue.png",
      )

      should_not be_page_url(
        "https://typemoon.fandom.com/f/p/4400000000000077950",
        "https://genshin-impact.fandom.com/pt-br/f",
      )

      should parse_url("https://vignette.wikia.nocookie.net/valkyriecrusade/images/c/c5/Crimson_Hatsune_H.png/revision/latest?cb=20180702031954").into(
        page_url: "https://valkyriecrusade.fandom.com/wiki/File:Crimson_Hatsune_H.png",
      )

      should parse_url("https://static.wikia.nocookie.net/age-of-ishtaria/images/f/f9/Union-List.png/revision/latest/scale-to-width-down/670?cb=20141219153314").into(
        page_url: "https://ishtaria.fandom.com/wiki/File:Union-List.png",
      )

      should parse_url("https://static.wikia.nocookie.net/atelierseries/images/2/22/Marie_%28Front_Page_Art%29.jpg/revision/latest/scale-to-width-down/670?cb=20130129113100").into(
        page_url: "https://atelier.fandom.com/wiki/File:Marie_(Front_Page_Art).jpg",
      )

      should parse_url("https://static.wikia.nocookie.net/kagura/images/9/9f/Kagurapedia_Header.png/revision/latest/scale-to-width-down/650?cb=20171016220119").into(
        page_url: "https://senrankagura.fandom.com/wiki/File:Kagurapedia_Header.png",
      )

      should parse_url("https://static.wikia.nocookie.net/gensin-impact/images/2/22/Character_Kamisato_Ayato_Card.png/revision/latest/scale-to-width-down/281?cb=20220204094446").into(
        page_url: "https://genshin-impact.fandom.com/wiki/File:Character_Kamisato_Ayato_Card.png",
      )

      should parse_url("http://vignette3.wikia.nocookie.net/neptunia/images/2/28/Plutia_B%2BNvZ.png/revision/latest?cb=20160420084622").into(
        page_url: "https://neptunia.fandom.com/wiki/File:Plutia_B%2BNvZ.png",
      )

      should parse_url("https://static.wikia.nocookie.net/zato/images/0/01/Cafe-meeting-halucination(%3F).png/revision/latest?cb=20260507115730").into(
        full_image_url: "https://static.wikia.nocookie.net/zato/images/0/01/Cafe-meeting-halucination(%3F).png?format=original",
        page_url: "https://zato.fandom.com/wiki/File:Cafe-meeting-halucination(%3F).png",
      )

      should parse_url("http://img3.wikia.nocookie.net/__cb20130523100711/typemoon/images/9/96/Caster_Extra_Takeuchi_design_1.png").into(
        page_url: "https://typemoon.fandom.com/wiki/File:Caster_Extra_Takeuchi_design_1.png",
      )

      should parse_url("https://static.wikia.nocookie.net/virtualyoutuber/images/c/c4/Alicia_Cotton_2nd_Outfit_2.png/revision/latest?cb=20211107035307&path-prefix=vi").into(
        page_url: "https://virtualyoutuber.fandom.com/vi/wiki/File:Alicia_Cotton_2nd_Outfit_2.png",
      )

      should parse_url("http://img3.wikia.nocookie.net/__cb20140404214519/typemoon/fr/images/f/fd/Aozaki_Aoko_Blue.png").into(
        page_url: "https://typemoon.fandom.com/fr/wiki/File:Aozaki_Aoko_Blue.png",
      )

      should parse_url("http://img3.wikia.nocookie.net/__cb20140404214519/typemoon/images/f/fd/Aozaki_Aoko_Blue.png/revision/latest?path-prefix=fr").into(
        page_url: "https://typemoon.fandom.com/fr/wiki/File:Aozaki_Aoko_Blue.png",
      )

      should parse_url("http://img3.wikia.nocookie.net/__cb20140404214519/typemoon/fr/images/thumb/f/fd/Aozaki_Aoko_Blue.png/500px-Aozaki_Aoko_Blue.png").into(
        page_url: "https://typemoon.fandom.com/fr/wiki/File:Aozaki_Aoko_Blue.png",
      )

      should parse_url("http://img3.wikia.nocookie.net/__cb20140404214519/typemoon/images/thumb/f/fd/Aozaki_Aoko_Blue.png/500px-Aozaki_Aoko_Blue.png?path-prefix=fr").into(
        full_image_url: "https://static.wikia.nocookie.net/typemoon/fr/images/f/fd/Aozaki_Aoko_Blue.png?format=original",
        page_url: "https://typemoon.fandom.com/fr/wiki/File:Aozaki_Aoko_Blue.png",
      )

      should parse_url("http://img3.wikia.nocookie.net/__cb20130520180921/allanimefanon/images/thumb/8/82/2560-1600-104761.jpg/2000px-2560-1600-104761.jpg").into(
        page_url: "https://allanimefanon.fandom.com/wiki/File:2560-1600-104761.jpg",
      )

      should parse_url("https://static.wikia.nocookie.net/p__/protagonist/images/3/3f/Yukiko_Amagi_(BlazBlue_Cross_Tag_Battle%2C_Character_Select_Artwork).png").into(
        page_url: "https://hero.fandom.com/wiki/File:Yukiko_Amagi_(BlazBlue_Cross_Tag_Battle,_Character_Select_Artwork).png",
      )

      # The wiki's name depends on the language as well as the image folder.
      should parse_url("https://static.wikia.nocookie.net/sword-art-online/images/a/ab/Foo.png").into(
        page_url: "https://swordartonline.fandom.com/wiki/File:Foo.png",
        profile_url: "https://swordartonline.fandom.com",
      )

      should parse_url(
        "https://static.wikia.nocookie.net/sword-art-online/ru/images/a/ab/Foo.png",
        "https://static.wikia.nocookie.net/sword-art-online/images/a/ab/Foo.png?path-prefix=ru",
      ).into(
        page_url: "https://sword-art-online.fandom.com/ru/wiki/File:Foo.png",
        profile_url: "https://sword-art-online.fandom.com/ru",
      )

      should parse_url(
        "https://static.wikia.nocookie.net/sao/es/images/a/ab/Foo.png",
        "https://static.wikia.nocookie.net/sao/images/a/ab/Foo.png?path-prefix=es",
      ).into(
        page_url: "https://swordartonline.fandom.com/es/wiki/File:Foo.png",
        profile_url: "https://swordartonline.fandom.com/es",
      )

      should parse_url("http://images.wikia.com/typemoon/images/8/80/Joan_i.png").into(
        full_image_url: "https://static.wikia.nocookie.net/typemoon/images/8/80/Joan_i.png?format=original",
        page_url: "https://typemoon.fandom.com/wiki/File:Joan_i.png",
      )

      should parse_url("http://images.wikia.com/capcomdatabase/images/0/0d/CannonSpikeBBHood.png").into(
        full_image_url: "https://static.wikia.nocookie.net/capcomdatabase/images/0/0d/CannonSpikeBBHood.png?format=original",
        page_url: "https://capcom.fandom.com/wiki/File:CannonSpikeBBHood.png",
      )

      should parse_url("http://images.wikia.com/nintendo/en/images/8/83/DinOoS.jpg").into(
        full_image_url: "https://static.wikia.nocookie.net/nintendo/en/images/8/83/DinOoS.jpg?format=original",
        page_url: "https://nintendo.fandom.com/wiki/File:DinOoS.jpg",
      )

      should parse_url("http://images.wikia.com/popnmusic/images/0/0d/Mimi_%28Eva%29.gif").into(
        full_image_url: "https://static.wikia.nocookie.net/popnmusic/images/0/0d/Mimi_(Eva).gif?format=original",
        page_url: "https://popnmusic.fandom.com/wiki/File:Mimi_(Eva).gif",
      )

      should parse_url("https://zato.fandom.com/wiki/File:Cafe-meeting-halucination(%3F).png").into(
        file: "Cafe-meeting-halucination(?).png",
        page_url: "https://zato.fandom.com/wiki/File:Cafe-meeting-halucination(%3F).png",
      )

      should parse_url("https://neptunia.fandom.com/wiki/File:Plutia_B%2BNvZ.png").into(
        file: "Plutia_B+NvZ.png",
        page_url: "https://neptunia.fandom.com/wiki/File:Plutia_B%2BNvZ.png",
      )

      should parse_url("https://typemoon.fandom.com/wiki/File:Aozaki%20Aoko%20Blue.png").into(
        file: "Aozaki Aoko Blue.png",
        page_url: "https://typemoon.fandom.com/wiki/File:Aozaki%20Aoko%20Blue.png",
      )

      should parse_url("http://typemoon.wikia.com/wiki/File:Memories_of_Trifas.png").into(
        page_url: "https://typemoon.fandom.com/wiki/File:Memories_of_Trifas.png",
        profile_url: "https://typemoon.fandom.com",
      )

      should parse_url("http://typemoon.wikia.com/wiki/Tamamo-no-Mae?file=Caster_Extra_Takeuchi_design_1.png").into(
        page_url: "https://typemoon.fandom.com/wiki/Tamamo-no-Mae?file=Caster_Extra_Takeuchi_design_1.png",
        profile_url: "https://typemoon.fandom.com",
      )

      should parse_url("http://fr.typemoon.wikia.com/wiki/File:Aozaki_Aoko_Blue.png").into(
        page_url: "https://typemoon.fandom.com/fr/wiki/File:Aozaki_Aoko_Blue.png",
        profile_url: "https://typemoon.fandom.com/fr",
      )

      should parse_url("https://typemoon.fandom.com/en/wiki/File:Memories_of_Trifas.png").into(
        page_url: "https://typemoon.fandom.com/wiki/File:Memories_of_Trifas.png",
        profile_url: "https://typemoon.fandom.com",
      )

      should parse_url("http://en.typemoon.wikia.com/wiki/File:Memories_of_Trifas.png").into(
        page_url: "https://typemoon.fandom.com/wiki/File:Memories_of_Trifas.png",
        profile_url: "https://typemoon.fandom.com",
      )

      should parse_url("https://www.wikia.com").into(
        page_url: nil,
        profile_url: nil,
      )

      should parse_url("https://www.typemoon.wikia.com/wiki/File:Memories_of_Trifas.png").into(
        page_url: nil,
        profile_url: nil,
      )

      should parse_url("https://static.wikia.nocookie.net/74a9f058-f816-4856-8aad-c398aa8a4c81/thumbnail/width/400/height/400").into(full_image_url: "https://static.wikia.nocookie.net/74a9f058-f816-4856-8aad-c398aa8a4c81?format=original")
      should parse_url("http://images3.wikia.nocookie.net/fireemblem/images/archive/2/2b/20080623085034%21Dorothy.JPG").into(full_image_url: nil, page_url: nil)
    end

    should parse_url("https://vignette.wikia.nocookie.net/valkyriecrusade/images/c/c5/Crimson_Hatsune_H.png/revision/latest?cb=20180702031954").into(site_name: "Fandom")

    should parse_url("https://static.wikia.nocookie.net/sao/images/a/ab/Foo.png?path-prefix=ja%0Aevil").into(
      profile_url: "https://sao.fandom.com",
      full_image_url: "https://static.wikia.nocookie.net/sao/images/f/f8/Foo.png?format=original",
    )
    should parse_url("https://static.wikia.nocookie.net/sao/images/a/ab/Foo.png?path-prefix=..%2F..%2Fevil").into(
      full_image_url: "https://static.wikia.nocookie.net/sao/images/f/f8/Foo.png?format=original",
    )
    should parse_url("https://typemoon.fandom.com/wiki/File:..%2F..%2Fevil").into(page_url: "https://typemoon.fandom.com/wiki/File:..%2F..%2Fevil")
    should parse_url("https://typemoon.fandom.com/wiki/File:%FF.png").into(page_url: "https://typemoon.fandom.com/wiki/File:%25FF.png")
    should parse_url("https://static.wikia.nocookie.net/sao/images/thumb/a/ab/Foo.png/500px-Foo.png?path-prefix=..%2F..%2Fevil").into(
      full_image_url: "https://static.wikia.nocookie.net/sao/images/f/f8/Foo.png?format=original",
    )
    should parse_url("https://vignette.wikia.nocookie.net/p__/images/3/3f/Yukiko_Amagi_%28BlazBlue_Cross_Tag_Battle%2C_Character_Select_Artwork%29.png/revision/latest?cb=20171119153335&path-prefix=protagonist").into(
      full_image_url: "https://static.wikia.nocookie.net/p__/protagonist/images/3/3f/Yukiko_Amagi_(BlazBlue_Cross_Tag_Battle,_Character_Select_Artwork).png?format=original",
    )
    should parse_url("https://static.wikia.nocookie.net/typemoon/images/b/b6/%E3%81%82.png").into(
      full_image_url: "https://static.wikia.nocookie.net/typemoon/images/c/c7/あ.png?format=original",
    )

    should parse_url("https://typemoon.fandom.com/wiki/Foo?file=%FF").into(bad_source?: false, profile_url: "https://typemoon.fandom.com")

    should parse_url("https://static.wikia.nocookie.net/evil.com%5C/images/3/3f/Foo.png").into(profile_url: nil, page_url: nil)
  end
end
