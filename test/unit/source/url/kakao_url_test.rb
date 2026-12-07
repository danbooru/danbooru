require "test_helper"

module Source::Tests::URL
  class KakaoUrlTest < ActiveSupport::TestCase
    context "Kakao URLs" do
      should parse_url("https://t1.daumcdn.net/thumb/R720x0/?fname=not%20a%20url").into(full_image_url: nil)
    end

    should parse_url("https://i1.daumcdn.net/thumb/x/?fname=%FF").into(page_url: nil)
  end
end
