require "test_helper"

module Source::Tests::URL
  class GalleriaUrlTest < ActiveSupport::TestCase
    context "Galleria URLs" do
      should be_image_url(
        "https://galleria-img.emotionflow.com/user_img9/40775/i660870_869.jpeg",
        "http://img01.emotionflow.com/galleria/user_img6/14169/141693874499122908405.png",
        "http://galleria.emotionflow.com/user_img6/12915/1291531674451216.png_480.jpg",
        "https://galleria.emotionflow.com/user_img9/136703/i701021_553.png",
      )

      should be_page_url(
        "https://galleria.emotionflow.com/40775/660870.html",
        "https://galleria.emotionflow.com/s/40775/660870.html",
        "https://galleria.emotionflow.com/IllustDetailV.jsp?ID=136703&TD=701021",
        "https://galleria.emotionflow.com/s/IllustDetailV.jsp?ID=136703&TD=701021",
      )

      should be_profile_url(
        "http://galleria.emotionflow.com/GalleryListGridV.jsp?ID=15878",
        "http://galleria.emotionflow.com/s/GalleryListGridV.jsp?ID=15878",
        "http://galleria.emotionflow.com/MyGalleryListV.jsp?ID=40948",
        "https://galleria.emotionflow.com/40775/gallery.html",
        "https://galleria.emotionflow.com/s/40775/gallery.html",
        "https://galleria.emotionflow.com/40775/創作/",
        "http://temp.emotionflow.com/7289/",
      )

      should parse_url("http://galleria.emotionflow.com/IllustDetailV.jsp", "http://galleria.emotionflow.com/IllustDetailV.jsp?TD=abc").into(page_url: nil, profile_url: nil)
    end

    should parse_url("https://galleria-img.emotionflow.com/user_img9/40775/i660870_869.jpeg").into(site_name: "Galleria")

    should parse_url("https://galleria.emotionflow.com/IllustDetailV.jsp?ID=9599&TD=1").into(user_id: "9599", post_id: "1")
    should parse_url("https://galleria.emotionflow.com/IllustDetailV.jsp?ID=1/../x&TD=1%26x%3D1").into(user_id: nil, post_id: nil)
    should parse_url("https://galleria.emotionflow.com/GalleryListGridV.jsp?ID=1%26x%3D1").into(user_id: nil)

    should parse_url("https://galleria.emotionflow.com/user_img9/40775/foo").into(user_id: nil, post_id: nil)

    should parse_url("https://galleria.emotionflow.com/IllustDetailV.jsp?ID=%FF").into(page_url: nil)

    should parse_url("https://galleria-img.emotionflow.com/user_img9/38279/i679579_387.jpeg_360.jpg?0716161312").into(user_id: "38279", post_id: "679579")
    should parse_url("https://galleria.emotionflow.com/user_img9/75596/i1549553512126_164.jpeg").into(user_id: "75596", post_id: nil, page_url: nil)
  end
end
