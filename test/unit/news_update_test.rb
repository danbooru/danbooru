require "test_helper"

class NewsUpdateTest < ActiveSupport::TestCase
  context "News updates:" do
    should "last 14 days by default" do
      assert_equal(14.days, NewsUpdate.new.duration)
    end

    should "expire based on when they were created, not when they were last edited" do
      news_update = create(:news_update, duration: 1.day)
      travel(23.hours)
      news_update.update!(message: "edited")

      assert_equal("Active", news_update.status)
      assert_equal([news_update], NewsUpdate.active.to_a)

      travel(2.hours)
      assert_equal("Expired", news_update.status)
      assert_equal([], NewsUpdate.active.to_a)
    end

    context "during validation" do
      should normalize_attribute(:message).from("  foo  ").to("foo")

      should_not allow_value("").for(:message)
      should_not allow_value(" ").for(:message)
      should_not allow_value("x" * 281).for(:message)

      should allow_value(1.day).for(:duration)
      should allow_value(14.days).for(:duration)
      should_not allow_value(nil).for(:duration).with_message("is not a valid duration")
      should_not allow_value(0.days).for(:duration).with_message("is not a valid duration")
      should_not allow_value(30.days).for(:duration).with_message("is not a valid duration")

      should_not allow_values(nil, "no").for(:is_deleted).with_message("must be true or false")

      should "not allow more than one active news update at a time" do
        create(:news_update)
        news_update = build(:news_update)

        assert_equal(false, news_update.valid?)
        assert_includes(news_update.errors[:base], "Can't have more than one active news update at a time")
      end
    end
  end
end
