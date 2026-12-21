FactoryBot.define do
  factory :post do
    md5 { SecureRandom.hex(16) }
    uploader
    tag_string { "tag1 tag2" }
    tag_count { 2 }
    tag_count_general { 2 }
    file_ext { "jpg" }
    image_width { 1500 }
    image_height { 1000 }
    file_size { 2000 }
    rating { "q" }
    source { Faker::Internet.url }
    media_asset

    # Post versions need a current user, so default to the uploader if none is set.
    to_create do |post|
      CurrentUser.user ? post.save! : CurrentUser.scoped(post.uploader) { post.save! }
    end

    # allows create(:pending_post), create(:deleted_post), etc
    factory(:pending_post) do
      is_pending { true }
      status { :pending }
    end
    factory(:flagged_post) do
      is_flagged { true }
      status { :flagged }
    end
    factory(:deleted_post) do
      is_deleted { true }
      status { :deleted }
    end

    factory :post_with_file do
      transient do
        filename { "jpg/test.jpg" }
        media_file { MediaFile.open("test/files/#{filename}") }
      end

      md5 { media_file.md5 }
      image_width { media_file.width }
      image_height { media_file.height }
      file_ext { media_file.file_ext }
      file_size { media_file.file_size }
      media_asset { MediaAsset.upload!(media_file) }
    end
  end
end
