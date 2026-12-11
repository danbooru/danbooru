require "test_helper"

module Source::Tests::URL
  class KakaoUrlTest < ActiveSupport::TestCase
    context "Kakao URLs" do
      should parse_url("https://t1.daumcdn.net/thumb/R720x0/?fname=not%20a%20url").into(full_image_url: nil)
    end

    should parse_url("https://i1.daumcdn.net/thumb/x/?fname=%FF").into(page_url: nil)

    should parse_url("https://img1.daumcdn.net/thumb/R1280x0/?scode=mtistory2&fname=https%3A%2F%2Fi.pximg.net%2Fimg-original%2Fimg%2F2014%2F10%2F03%2F18%2F10%2F20%2F46324488_p0.png").into(full_image_url: nil)
  end
end
