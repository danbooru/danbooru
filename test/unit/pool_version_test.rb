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

    should "report when the pool was deleted, undeleted, deactivated, and activated" do
      as(create(:user)) { @pool.update!(is_deleted: true) }
      as(create(:user)) { @pool.update!(is_deleted: false) }
      as(create(:user)) { @pool.update!(is_active: false) }
      as(create(:user)) { @pool.update!(is_active: true) }
      deleted, undeleted, deactivated, activated = @pool.versions.order(:id).last(4)

      assert_equal([true, false, false, false], [deleted.was_deleted?, deleted.was_undeleted?, deleted.was_deactivated?, deleted.was_activated?])
      assert_equal([false, true, false, false], [undeleted.was_deleted?, undeleted.was_undeleted?, undeleted.was_deactivated?, undeleted.was_activated?])
      assert_equal([false, false, true, false], [deactivated.was_deleted?, deactivated.was_undeleted?, deactivated.was_deactivated?, deactivated.was_activated?])
      assert_equal([false, false, false, true], [activated.was_deleted?, activated.was_undeleted?, activated.was_deactivated?, activated.was_activated?])
      assert_equal(false, deleted.posts_changed?)
    end

    should "not report a pool as undeleted or deactivated again when it's edited while deleted and inactive" do
      as(create(:user)) { @pool.update!(is_deleted: true, is_active: false) }
      as(create(:user)) { @pool.update!(description: "edited") }
      version = @pool.versions.order(:id).last

      assert_equal(false, version.was_deleted?)
      assert_equal(false, version.was_undeleted?)
      assert_equal(false, version.was_deactivated?)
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
