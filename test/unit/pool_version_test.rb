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

    should "not be created if the pool's save is rolled back" do
      assert_no_difference("PoolVersion.count") do
        Pool.transaction do
          as(create(:user)) { @pool.update!(name: "new_name") }
          raise ActiveRecord::Rollback
        end
      end
    end

    should "be compared to the latest version, even if it has a later timestamp" do
      @second.update!(updated_at: 1.day.from_now)
      as(create(:user)) { @pool.update!(post_ids: []) }

      version = @pool.versions.find_by!(version: 3)
      assert_equal([@post.id], version.removed_post_ids)
      assert_equal(false, version.name_changed)
    end
  end
end
