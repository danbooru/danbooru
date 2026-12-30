require "test_helper"

class CacheTest < ActiveSupport::TestCase
  context "Cache" do
    should "expire values written with put" do
      Cache.put("foo", "bar", 1.hour)
      assert_equal("bar", Cache.read("foo"))

      travel(2.hours) { assert_nil(Cache.read("foo")) }
    end

    should "expire values written with fetch" do
      assert_equal("bar", Cache.get("foo", 1.hour) { "bar" })
      assert_equal("bar", Cache.get("foo", 1.hour) { "baz" })

      travel(2.hours) { assert_equal("baz", Cache.get("foo", 1.hour) { "baz" }) }
    end

    should "only generate the keys that aren't cached with get_multi, once each" do
      assert_equal({ "a" => "A", "b" => "B" }, Cache.get_multi(%w[a b a], "test", 1.minute) { |keys| keys.index_with(&:upcase) })
      assert_equal({ "a" => "A", "b" => "B", "c" => "c again" }, Cache.get_multi(%w[c b a c], "test", 1.minute) { |keys| keys.index_with { |key| "#{key} again" } })
      assert_equal({}, Cache.get_multi([], "test", 1.minute) { { "a" => "not used" } })
    end

    should "not allow writing values without an expiry" do
      assert_raises(ArgumentError) { Cache.put("foo", "bar", nil) }
      assert_raises(ArgumentError) { Cache.get("foo", nil) { "bar" } }
      assert_raises(ArgumentError) { Cache.get("foo", 1.hour) }
      assert_raises(ArgumentError) { Cache.get_multi(["foo"], "prefix", nil) { { "foo" => "bar" } } }
      assert_nil(Cache.read("foo"))
    end
  end
end
