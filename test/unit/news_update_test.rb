require "test_helper"

class NewsUpdateTest < ActiveSupport::TestCase
  context "News updates:" do
    should "last 14 days by default" do
      assert_equal(14.days, NewsUpdate.new.duration)
    end

    context "during validation" do
      should normalize_attribute(:message).from("  foo  ").to("foo")

      should_not allow_value("").for(:message)
      should_not allow_value(" ").for(:message)
      should_not allow_value("x" * 281).for(:message)

      should_not allow_value(0.days).for(:duration).with_message("must be between 1 and 30 days")
      should_not allow_value(31.days).for(:duration).with_message("must be between 1 and 30 days")

      should "not allow more than one active news update at a time" do
        create(:news_update)
        news_update = build(:news_update)

        assert_equal(false, news_update.valid?)
        assert_includes(news_update.errors[:base], "Can't have more than one active news update at a time")
      end
    end
  end
end
