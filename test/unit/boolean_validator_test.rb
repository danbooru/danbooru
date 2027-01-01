require "test_helper"

class BooleanValidatorTest < ActiveSupport::TestCase
  class TestNewsUpdate < ApplicationRecord
    self.table_name = "news_updates"

    attr_accessor :notify

    validates :notify, boolean: true
  end

  context "BooleanValidator" do
    setup do
      @news_update = create(:news_update)
    end

    should "accept true values" do
      [true, 1, "1", "true", "TRUE", "t", "yes", "on"].each do |value|
        @news_update.is_deleted = value
        assert_equal(true, @news_update.valid?, value.inspect)
        assert_equal(true, @news_update.is_deleted)
      end
    end

    should "accept false values" do
      @news_update.update!(is_deleted: true)

      [false, 0, "0", "false", "FALSE", "f", "off"].each do |value|
        @news_update.is_deleted = value
        assert_equal(true, @news_update.valid?, value.inspect)
        assert_equal(false, @news_update.is_deleted)
      end
    end

    should "not accept null, blank, or unknown values" do
      [nil, "", " ", "abc", "2", 2, "no", "true\nabc"].each do |value|
        @news_update.is_deleted = value
        assert_equal(false, @news_update.valid?, value.inspect)
        assert_equal(["must be true or false"], @news_update.errors[:is_deleted])
      end
    end

    should "not accept unknown values when the attribute is already true" do
      @news_update.update!(is_deleted: true)
      @news_update.is_deleted = "no"

      assert_equal(false, @news_update.valid?)
      assert_equal(["must be true or false"], @news_update.errors[:is_deleted])
    end

    should "check the given value of a plain accessor" do
      assert_equal(true, TestNewsUpdate.new(notify: "yes").valid?)
      assert_equal(true, TestNewsUpdate.new(notify: "off").valid?)

      [nil, "", "abc", "no"].each do |value|
        news_update = TestNewsUpdate.new(notify: value)
        assert_equal(false, news_update.valid?, value.inspect)
        assert_equal(["must be true or false"], news_update.errors[:notify])
      end
    end
  end
end
