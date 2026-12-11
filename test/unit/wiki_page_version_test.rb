require "test_helper"

class WikiPageVersionTest < ActiveSupport::TestCase
  context "A wiki page version" do
    setup do
      @user = create(:user)
      @wiki_page = as(@user) { create(:wiki_page, other_names: ["foo"]) }
      as(create(:user)) { @wiki_page.update!(other_names: ["bar"], is_deleted: true) }
      @first, @second = @wiki_page.versions.order(:id).to_a
    end

    should "report the changes from the previous version" do
      assert_equal(true, @second.other_names_edited?)
      assert_equal(true, @second.was_deleted?)
      assert_equal(false, @second.was_undeleted?)
    end

    should "not report any changes for the first version" do
      assert_equal(false, @first.other_names_edited?)
      assert_equal(false, @first.was_deleted?)
      assert_equal(false, @first.was_undeleted?)
      assert_equal(false, @first.was_locked?)
      assert_equal(false, @first.was_unlocked?)
    end

    should "not override the dirty tracking method for other_names" do
      version = WikiPageVersion.new(other_names: ["foo"])

      assert_equal(true, version.other_names_changed?)
    end
  end
end
