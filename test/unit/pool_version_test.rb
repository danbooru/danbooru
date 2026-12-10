require "test_helper"

class PoolVersionTest < ActiveSupport::TestCase
  context "A pool version" do
    setup do
      @user = create(:user)
      @post = create(:post)
      @pool = as(@user) { create(:pool) }
      as(create(:user)) { @pool.update!(post_ids: [@post.id]) }
      @first, @second = @pool.versions.order(:id).to_a
    end

    should "report the changes from the previous version" do
      assert_equal(true, @second.posts_changed?)
      assert_equal(false, @second.was_deleted?)
    end

    should "not report any changes for the first version" do
      assert_equal(false, @first.posts_changed?)
      assert_equal(false, @first.was_deleted?)
      assert_equal(false, @first.was_undeleted?)
      assert_equal(false, @first.was_activated?)
      assert_equal(false, @first.was_deactivated?)
    end
  end
end
