require "test_helper"

module Source::Tests::URL
  class KakaoUrlTest < ActiveSupport::TestCase
    context "Kakao URLs" do
      should parse_url("https://t1.daumcdn.net/thumb/R720x0/?fname=not%20a%20url").into(full_image_url: nil)

      should parse_url("https://img1.daumcdn.net/thumb/R1280x0/?scode=mtistory2&fname=https%3A%2F%2Ft1.daumcdn.net%2Fcfile%2Ftistory%2F99A3CF4B5C2AFDF806").into(
        full_image_url: "https://t1.daumcdn.net/cfile/tistory/99A3CF4B5C2AFDF806?original",
      )

      should parse_url("https://img1.daumcdn.net/thumb/R1280x0/?scode=mtistory2&fname=https%3A%2F%2Fblog.kakaocdn.net%2Fdn%2FRA1tu%2FbtsFf2xGLbg%2FVzHK4tqMEWkeqUgDBxSkkK%2Fimg.jpg").into(
        full_image_url: "https://blog.kakaocdn.net/dn/RA1tu/btsFf2xGLbg/VzHK4tqMEWkeqUgDBxSkkK/img.jpg",
      )
    end

    should parse_url("https://i1.daumcdn.net/thumb/x/?fname=%FF").into(page_url: nil)

    should parse_url("https://img1.daumcdn.net/thumb/R1280x0/?scode=mtistory2&fname=https%3A%2F%2Fi.pximg.net%2Fimg-original%2Fimg%2F2014%2F10%2F03%2F18%2F10%2F20%2F46324488_p0.png").into(full_image_url: nil)
  end
end
