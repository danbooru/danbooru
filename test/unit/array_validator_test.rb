require "test_helper"

class ArrayValidatorTest < ActiveSupport::TestCase
  class TestPool < ApplicationRecord
    self.table_name = "pools"

    attribute :id, :id

    validates :post_ids, array: { numericality: { only_integer: true, less_than: 100 }, exclusion: { in: [13] }}
  end

  class TestArtist < ApplicationRecord
    self.table_name = "artists"

    attribute :id, :id

    normalizes :other_names, with: ->(names) { names.map(&:strip) }
    validates :other_names, array: { length: { maximum: 3 }}
  end

  context "ArrayValidator" do
    should "accept arrays where every item is valid" do
      assert_equal(true, TestPool.new(post_ids: []).valid?)
      assert_equal(true, TestPool.new(post_ids: [1]).valid?)
      assert_equal(true, TestPool.new(post_ids: ["1", 2]).valid?)
    end

    should "check numericality before the items are converted to the column's type" do
      pool = TestPool.new(post_ids: [1, "2abc"])

      assert_equal([1, 2], pool.post_ids)
      assert_equal(false, pool.valid?)
      assert_equal(["is not a number"], pool.errors[:post_ids])
    end

    should "check items added to the array in place" do
      pool = TestPool.new(post_ids: [1])
      pool.post_ids << nil

      assert_equal(false, pool.valid?)
      assert_equal(["is not a number"], pool.errors[:post_ids])
    end

    should "check the items after they're normalized, except for numericality" do
      assert_equal(true, TestArtist.new(other_names: ["  abc  "]).valid?)

      artist = TestArtist.new(other_names: ["abc", "  abcd  "])
      assert_equal(false, artist.valid?)
      assert_equal(["is too long (maximum is 3 characters)"], artist.errors[:other_names])
    end

    should "check every item with every validator" do
      pool = TestPool.new(post_ids: [1, 100])
      assert_equal(false, pool.valid?)
      assert_equal(["must be less than 100"], pool.errors[:post_ids])

      pool = TestPool.new(post_ids: [1, 13])
      assert_equal(false, pool.valid?)
      assert_equal(["is reserved"], pool.errors[:post_ids])
    end

    should "only add one error when several items are invalid" do
      pool = TestPool.new(post_ids: ["a", "b", 13, 100])

      assert_equal(false, pool.valid?)
      assert_equal(["is not a number"], pool.errors[:post_ids])
    end

    should "check the saved items when the array hasn't been changed" do
      pool = TestPool.new(name: "test2", post_ids: [1, 2])
      pool.save!(validate: false)
      pool = TestPool.find(pool.id)
      assert_equal(true, pool.valid?)

      pool = TestPool.new(name: "test100", post_ids: [1, 100])
      pool.save!(validate: false)
      pool = TestPool.find(pool.id)
      assert_equal(false, pool.valid?)
      assert_equal(["must be less than 100"], pool.errors[:post_ids])
    end
  end
end
