require "test_helper"

class DanbooruHelpersTest < ActiveSupport::TestCase
  context "Danbooru::Helpers" do
    context "duration_to_hhmmssms method" do
      should "format durations" do
        assert_equal("0:00.000", Danbooru::Helpers.duration_to_hhmmssms(0))
        assert_equal("0:01.500", Danbooru::Helpers.duration_to_hhmmssms(1.5))
        assert_equal("59:59.000", Danbooru::Helpers.duration_to_hhmmssms(3599))
        assert_equal("1:00:00.000", Danbooru::Helpers.duration_to_hhmmssms(3600))
        assert_equal("1:02:03.250", Danbooru::Helpers.duration_to_hhmmssms(3723.25))
        assert_equal("74:00:00.500", Danbooru::Helpers.duration_to_hhmmssms(3.days + 2.hours + 0.5))
        assert_equal("1:00.000", Danbooru::Helpers.duration_to_hhmmssms(59.9996))
        assert_equal("1:00:00.000", Danbooru::Helpers.duration_to_hhmmssms(3599.9996))
      end
    end
  end
end
