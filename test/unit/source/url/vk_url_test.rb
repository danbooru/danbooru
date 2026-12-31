require "test_helper"

module Source::Tests::URL
  class VkUrlTest < ActiveSupport::TestCase
    context "Vk URLs" do
      should be_image_url(
        "https://sun9-69.userapi.com/impg/VJBWV0vYZJLRhFBkQxaVtVo9_givXP6BycJJow/RBoOQ0nHMNc.jpg?size=1200x1600&quality=96&sign=73e562b2f74629cba714f7a348d0e815&type=album",
      )

      should be_page_url(
        "https://vk.com/wall-185765571_2635",
        "https://vk.com/wall194141788_4201",
        "https://vk.com/photo-185765571_457240497?list=album-185765571_00",
        "https://vk.com/public191516762?w=wall-191516762_2283",
        "https://vk.com/enigmasblog?w=wall-185765571_2636",
        "https://vk.com/sgips?z=album-111670353_227001377",
        "https://vk.com/sgips?z=photo-111670353_457285023%2Fwall-111670353_64279",
        "https://vk.com/the.dark.mangaka?z=video-162468097_456239018%2Fvideos-162468097%2Fpl_-162468097_-2",
        "https://vk.com/@sgips-tri-istorii-o-lovce",
        "https://vk.ru/album455763461_00?z=photo455763461_457250373%2Falbum455763461_00",
        "https://vk.ru/wall-185765571_2635",
        "https://m.vk.ru/wall-221992613_185",
        "https://vkontakte.ru/photo-185765571_457240497?list=album-185765571_00",
      )

      should be_profile_url(
        "https://vk.com/wall-185765571",
        "https://vk.com/wall194141788",
        "https://vk.com/enigmasblog",
        "https://vk.com/enigmasblog/Fullart",
        "https://vk.com/video/@sgips",
        "https://vk.com/clips/sgips",
        "https://vk.com/@sgips",
        "https://vk.com/id194141788",
        "https://vk.ru/enigmasblog",
        "https://vk.ru/id194141788",
      )

      should be_bad_source(
        "https://vk.com/away.php?to=https%3A%2F%2Fwww.google.com",
      )

      should parse_url("https://sun9-82.userapi.com/s/v1/ig2/AFxC0mg2RFaJNkKI-2SZI0MRJh7j3LPA3IxwyR3NWjv7c-ORpcoUAqPIRM-q1agdATTZAQDhKWosNajAOieOQG5O.jpg?quality=96").into(full_image_url: "https://sun9-82.userapi.com/s/v1/ig2/AFxC0mg2RFaJNkKI-2SZI0MRJh7j3LPA3IxwyR3NWjv7c-ORpcoUAqPIRM-q1agdATTZAQDhKWosNajAOieOQG5O.jpg?quality=96&cs=99999x99999")
      should parse_url("http://sun4.dataix-kz-akkol.userapi.com/c854320/v854320725/772f0/W3F-BmEDE5c.jpg").into(full_image_url: "https://pp.userapi.com/c854320/v854320725/772f0/W3F-BmEDE5c.jpg")
      should parse_url("https://vk.com/away.php?to=https%3A%2F%2Fwww.google.com").into(extractor_class: Source::Extractor::URLShortener)
      should parse_url("https://vk.com/wall-185765571_2635").into(extractor_class: Source::Extractor::Vk, wall_id: "-185765571", mobile_url: "https://m.vk.com/wall-185765571_2635")
      should parse_url("https://vk.com/photo-143305139_457245182?list=wall-143305139_11133").into(wall_id: nil, mobile_url: "https://m.vk.com/photo-143305139_457245182?list=wall-143305139_11133")
      should parse_url("https://vk.com/enigmasblog").into(mobile_url: nil, wall_id: nil)

      should parse_url("https://vk.com/sgips?z=photo-111670353_457285023%2Falbum-111670353_00%2Frev").into(page_url: "https://vk.com/?z=photo-111670353_457285023/album-111670353_00", mobile_url: "https://m.vk.com/photo-111670353_457285023?list=album-111670353_00", profile_url: "https://vk.com/sgips")
    end

    should parse_url("https://sun9-69.userapi.com/impg/VJBWV0vYZJLRhFBkQxaVtVo9_givXP6BycJJow/RBoOQ0nHMNc.jpg?size=1200x1600&quality=96&sign=73e562b2f74629cba714f7a348d0e815&type=album").into(site_name: "Vk")
    should parse_url("https://vk.ru/album455763461_00?z=photo455763461_457250373%2Falbum455763461_00").into(page_url: "https://vk.com/?z=photo455763461_457250373/album455763461_00")
    should parse_url("https://vk.com/?z=photo455763461_457250373/album455763461_00").into(page_url: "https://vk.com/?z=photo455763461_457250373/album455763461_00", profile_url: "https://vk.com/wall455763461", bad_source?: false)
    should parse_url("https://vk.com/?z=photo-143305139_457245182%2Fwall-143305139_11133").into(page_url: "https://vk.com/?z=photo-143305139_457245182/wall-143305139_11133", bad_source?: false)
    should parse_url("https://vk.ru/wall-185765571_2635").into(page_url: "https://vk.com/wall-185765571_2635")
    should parse_url("https://vk.com/club111670353").into(profile_url: "https://vk.com/wall-111670353")
    should parse_url("https://vk.com/public111347180").into(profile_url: "https://vk.com/wall-111347180")
    should parse_url("https://vk.com/event111347180").into(profile_url: "https://vk.com/wall-111347180")
    should parse_url("https://vk.com/id194141788").into(profile_url: "https://vk.com/id194141788")

    should parse_url("https://vk.com/doc-111670353_502376172?hash=TTii3BdlGkIC4jg5gogivpeGzfVnO641Tm1XojRZ5yk").into(doc_hash: "TTii3BdlGkIC4jg5gogivpeGzfVnO641Tm1XojRZ5yk", mobile_url: "https://m.vk.com/doc-111670353_502376172?hash=TTii3BdlGkIC4jg5gogivpeGzfVnO641Tm1XojRZ5yk")
    should parse_url("https://vk.com/doc-111670353_502376172?hash=1%26x%3D1").into(doc_hash: nil)

    context "Malformed URLs" do
      should parse_url("https://vk.com/sgips?z=photo-1_2%2F").into(page_url: "https://vk.com/photo-1_2")
      should parse_url("https://vk.com/?z=foo").into(page_url: nil, profile_url: nil, bad_source?: true)
      should parse_url("https://vk.com/?z=%2F").into(page_url: nil, profile_url: nil, bad_source?: true)
      should parse_url("https://vk.com/sgips?z=%2F").into(page_url: nil, profile_url: "https://vk.com/sgips")
      should parse_url("https://vk.com/sgips?z=foo%0Aphoto-1_2").into(page_url: nil)
      should parse_url("https://vk.com/photo-1_2?list=foo%0Aalbum-3_4").into(page_url: "https://vk.com/photo-1_2")
      should parse_url("https://vk.com/wall1foo").into(profile_url: "https://vk.com/wall1foo")
      should parse_url("https://vk.com/club-5").into(profile_url: "https://vk.com/wall-5")
    end

    should parse_url("https://vk.com/@sgips-tri-istorii-o-lovce").into(username: "sgips", article_slug: "tri-istorii-o-lovce", page_url: "https://vk.com/@sgips-tri-istorii-o-lovce", profile_url: "https://vk.com/sgips")
    should parse_url("https://vk.com/@sgips").into(username: "sgips", page_url: nil, profile_url: "https://vk.com/sgips")
    should parse_url("https://vk.com/@-foo").into(username: nil, page_url: nil, profile_url: nil)
    should parse_url("https://vk.com/Login").into(username: nil, profile_url: nil)

    should parse_url("https://sun9-69.userapi.com/impg/RBoOQ0nHMNc.jpg").into(full_image_url: "https://pp.userapi.com/RBoOQ0nHMNc.jpg")

    should parse_url("https://vk.com/photos123").into(username: nil, profile_url: "https://vk.com/wall123")
    should parse_url("https://vk.com/docs123").into(username: nil, profile_url: "https://vk.com/wall123")
    should parse_url("https://vk.com/board123").into(username: nil, profile_url: "https://vk.com/wall-123")

    should parse_url("https://vk.com/feed?z=photo-143305139_457245182%2Falbum-143305139_00").into(username: nil, page_url: "https://vk.com/?z=photo-143305139_457245182/album-143305139_00", profile_url: "https://vk.com/wall-143305139")
    should parse_url("https://vk.com/Video?z=video-162468097_456239018").into(username: nil, page_url: "https://vk.com/video-162468097_456239018", profile_url: "https://vk.com/wall-162468097")
    should parse_url("https://vk.com/search?z=photo-111670353_457285023").into(username: nil, profile_url: "https://vk.com/wall-111670353")
    should parse_url("https://vk.com/im").into(username: nil, profile_url: nil)
    should parse_url("https://vk.com/feed?w=wall-185765571_2636").into(username: nil, page_url: "https://vk.com/wall-185765571_2636", profile_url: "https://vk.com/wall-185765571")
    should parse_url("https://vk.com/search?w=wall-185765571_2636").into(username: nil, page_url: "https://vk.com/wall-185765571_2636", profile_url: "https://vk.com/wall-185765571")
    should parse_url("https://vk.com/im?w=foo").into(username: nil, page_url: nil, profile_url: nil)
    should parse_url("https://vk.com/foo%3F?z=photo-111670353_457285023").into(username: nil, profile_url: "https://vk.com/wall-111670353")
    should parse_url("https://vk.com/@sgips?z=photo-111670353_457285023").into(username: "sgips", page_url: "https://vk.com/photo-111670353_457285023", profile_url: "https://vk.com/sgips")
    should parse_url("https://vk.com/@sgips-tri-istorii-o-lovce?z=photo-111670353_457285023").into(username: "sgips", article_slug: nil, page_url: "https://vk.com/photo-111670353_457285023", profile_url: "https://vk.com/sgips")
    should parse_url("https://vk.com/@-foo?z=photo-111670353_457285023").into(username: nil, page_url: "https://vk.com/photo-111670353_457285023")
  end
end
