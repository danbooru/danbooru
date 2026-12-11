require "test_helper"

class NoteVersionTest < ActiveSupport::TestCase
  context "A note version" do
    setup do
      @user = create(:user)
      @note = as(@user) { create(:note) }
      as(create(:user)) { @note.update!(x: @note.x + 1, width: @note.width + 1, is_active: false) }
      @first, @second = @note.versions.order(:id).to_a
    end

    should "report the changes from the previous version" do
      assert_equal(true, @second.was_moved?)
      assert_equal(true, @second.was_resized?)
      assert_equal(true, @second.was_deleted?)
      assert_equal(false, @second.was_undeleted?)
    end

    should "not report any changes for the first version" do
      assert_equal(false, @first.was_moved?)
      assert_equal(false, @first.was_resized?)
      assert_equal(false, @first.was_deleted?)
      assert_equal(false, @first.was_undeleted?)
    end
  end
end
