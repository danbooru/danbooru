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

    should "not allow writing values without an expiry" do
      assert_raises(ArgumentError) { Cache.put("foo", "bar", nil) }
      assert_raises(ArgumentError) { Cache.get("foo", nil) { "bar" } }
      assert_raises(ArgumentError) { Cache.get("foo", 1.hour) }
      assert_raises(ArgumentError) { Cache.get_multi(["foo"], "prefix", nil) { { "foo" => "bar" } } }
      assert_nil(Cache.read("foo"))
    end
  end
end
