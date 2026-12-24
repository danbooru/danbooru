require "test_helper"

module Source::Tests::URL
  class MisskeyUrlTest < ActiveSupport::TestCase
    context "Misskey URLs" do
      should be_image_url(
        "https://s3.arkjp.net/misskey/thumbnail-10c4379a-b999-4148-9d32-7bb6f22453bf.webp",
        "https://s3.arkjp.net/misskey/7d2adf4a-b2dd-40b4-ba27-916e44f7bd48.png",
        "https://media.misskeyusercontent.jp/io/dfca7bd4-c073-4ea0-991f-313ab3a77847.png",
        "https://media.misskeyusercontent.com/io/thumbnail-e9f307e4-3fad-435f-91b6-3768d688491d.webp",
        "https://media.misskeyusercontent.com/io/webpublic-a2cdd9c7-0449-4a61-b453-b5c7b2134677.png",
        "https://proxy.misskeyusercontent.com/image.webp?url=https%3A%2F%2Fimg.pawoo.net%2Fmedia_attachments%2Ffiles%2F111%2F232%2F575%2F490%2F284%2F147%2Foriginal%2F9aaf0c71a41b5647.jpeg",
        "https://media.misskeyusercontent.com/misskey/7d2adf4a-b2dd-40b4-ba27-916e44f7bd48.png",
        "https://nos3.arkjp.net/image.webp?url=https%3A%2F%2Fimg.pawoo.net%2Fmedia_attachments%2Ffiles%2F110%2F314%2F466%2F230%2F358%2F806%2Foriginal%2F6fbcc38659d3cb97.jpeg",
        "https://s3.arkjp.net/misskey/930fe4fb-c07b-4439-804e-06fb472d698f.gif",
        "https://files.misskey.art//webpublic-94d9354f-ddba-406b-b878-4ce02ccfa505.webp",
        "https://file.misskey.design/post/webpublic-ac7072e9-812f-460b-ad24-1f303a62f0b4.webp",
      )

      should be_image_sample(
        "https://s3.arkjp.net/misskey/thumbnail-10c4379a-b999-4148-9d32-7bb6f22453bf.webp",
        "https://media.misskeyusercontent.jp/io/thumbnail-dcab49b3-4ad3-4455-aea0-28aa81ecca48",
      )

      should be_page_url(
        "https://misskey.io/notes/9bxaf592x6",
      )

      should be_profile_url(
        "https://misskey.io/@ixy194",
        "https://misskey.io/users/9bpemdns40",
      )

      should be_secondary_url(
        "https://misskey.io/users/9bpemdns40",
      )

      should_not be_secondary_url(
        "https://misskey.io/@ixy194",
      )

      should_not be_image_url(
        "https://media.misskeyusercontent.com",
      )

      should_not be_image_sample(
        "https://s3.arkjp.net/misskey/7d2adf4a-b2dd-40b4-ba27-916e44f7bd48.png",
        "https://media.misskeyusercontent.jp/io/webpublic-dcab49b3-4ad3-4455-aea0-28aa81ecca48",
        "https://misskey.io/notes/9ktdpaq840",
      )

      should_not be_page_url(
        "https://misskey.io/@",
      )

      should_not be_profile_url(
        "https://misskey.io/users/",
        "https://misskey.io/user-info/",
      )

      should parse_url("https://misskey.io/notes/9bxaf592x6#pswp").into(
        page_url: "https://misskey.io/notes/9bxaf592x6",
        note_id: "9bxaf592x6",
        user_id: nil,
        username: nil,
      )

      should parse_url("https://misskey.io/user-info/9bpemdns40").into(
        profile_url: "https://misskey.io/users/9bpemdns40",
        user_id: "9bpemdns40",
        username: nil,
      )

      should parse_url("https://misskey.io/@ixy194").into(
        user_id: nil,
        username: "ixy194",
      )

      should parse_url("https://misskey.io/users/9bpemdns40").into(
        user_id: "9bpemdns40",
        username: nil,
      )

      should parse_url("https://misskey.io/play/9p3itbedgcal048f").into(play_id: "9p3itbedgcal048f", page_url: "https://misskey.io/play/9p3itbedgcal048f")
    end

    should parse_url("https://media.misskeyusercontent.com/io/thumbnail-e9f307e4-3fad-435f-91b6-3768d688491d.webp").into(site_name: "Misskey.io")
    should parse_url("https://media.misskeyusercontent.jp/io/dfca7bd4-c073-4ea0-991f-313ab3a77847.png").into(site_name: "Misskey.io")
    should parse_url("https://s3.arkjp.net/misskey/thumbnail-10c4379a-b999-4148-9d32-7bb6f22453bf.webp").into(site_name: "Misskey.io")
    should parse_url("https://files.misskey.art//webpublic-94d9354f-ddba-406b-b878-4ce02ccfa505.webp").into(site_name: "Misskey.art")
    should parse_url("https://file.misskey.design/post/webpublic-ac7072e9-812f-460b-ad24-1f303a62f0b4.webp").into(site_name: "Misskey.design")
  end
end
