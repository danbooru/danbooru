require "test_helper"

module Source::Tests::URL
  class NoteUrlTest < ActiveSupport::TestCase
    context "Note URLs" do
      should be_image_url(
        "https://assets.st-note.com/img/1623726537463-B8LOZ1JZUS.png?width=2000&height=2000&fit=bounds&format=jpg&quality=85",
        "https://assets.st-note.com/production/uploads/images/14533920/profile_812af2baf1a6eb05c62182d43b0cbdbe.png?width=60",
      )

      should be_page_url(
        "https://note.com/koma_labo/n/n32fb90fac512",
        "https://note.mu/koma_labo/n/n32fb90fac512",
      )

      should be_profile_url(
        "https://note.com/koma_labo",
        "https://note.mu/koma_labo",
      )

      should parse_url("https://assets.st-note.com/img/1623726537463-B8LOZ1JZUS.png?width=2000&height=2000&fit=bounds&format=jpg&quality=85").into(
        full_image_url: "https://d2l930y2yx77uc.cloudfront.net/img/1623726537463-B8LOZ1JZUS.png",
      )

      should parse_url("https://assets.st-note.com/img/1623726537463-B8LOZ1JZUS.png").into(
        full_image_url: "https://d2l930y2yx77uc.cloudfront.net/img/1623726537463-B8LOZ1JZUS.png",
      )

      should parse_url("https://note-cakes-web-dev.s3.amazonaws.com/img/1623726537463-B8LOZ1JZUS.png").into(
        full_image_url: "https://d2l930y2yx77uc.cloudfront.net/img/1623726537463-B8LOZ1JZUS.png",
      )

      should parse_url("https://assets.st-note.com/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg").into(
        full_image_url: "https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg",
      )

      should parse_url("https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg").into(
        full_image_url: "https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg",
      )

      should parse_url("https://note-cakes-web-dev.s3.amazonaws.com/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg").into(
        full_image_url: "https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/17105324/c647f6629bcfe2638e23924d96a7aae4.jpeg",
      )
    end

    should parse_url("https://assets.st-note.com/img/1623726537463-B8LOZ1JZUS.png?width=2000&height=2000&fit=bounds&format=jpg&quality=85").into(site_name: "Note")

    should parse_url("https://d2l930y2yx77uc.cloudfront.net/production/uploads/images/17105324/xyz.jpeg").into(full_image_url: nil)
    should parse_url("https://note.com/n/n1234567890ab").into(username: nil, page_url: "https://note.com/n/n1234567890ab")

    should parse_url("https://note.com/n/n32fb90fac512").into(username: nil, post_id: "n32fb90fac512", page_url: "https://note.com/n/n32fb90fac512", profile_url: nil)
    should parse_url("https://www.note.com/n/n32fb90fac512").into(post_id: "n32fb90fac512", page_url: "https://note.com/n/n32fb90fac512", profile_url: nil)
    should parse_url("https://note.mu/n/n32fb90fac512").into(post_id: "n32fb90fac512", page_url: "https://note.com/n/n32fb90fac512", profile_url: nil)
    should parse_url("https://biz.note.com/n/n45e0b603c87e").into(page_url: "https://biz.note.com/n/n45e0b603c87e", profile_url: "https://biz.note.com")

    should parse_url("https://note.com/search?q=x").into(username: nil, profile_url: nil)
    should parse_url("https://note.com/Search?q=x").into(username: nil, profile_url: nil)
    should parse_url("https://note.com/api/v2/foo").into(username: nil, profile_url: nil)
  end
end
