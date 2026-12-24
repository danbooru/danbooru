require "test_helper"

class TagVersionTest < ActiveSupport::TestCase
  context "TagVersion" do
    setup do
      @user = create(:user)
      @tag = create(:tag, name: "test", created_at: 1.year.ago, updated_at: 1.year.ago)
      travel_to(2.days.ago) { @tag.update!(category: Tag.categories.character, updater: @user) }
      travel_to(1.day.ago) { @tag.update!(is_deprecated: true, updater: @user) }
      @first, @second, @third = @tag.versions.to_a
    end

    context "#versioned_attributes" do
      should "return the tag's attributes as of the version" do
        assert_equal({ "name" => "test", "category" => Tag.categories.character, "is_deprecated" => false }, @second.versioned_attributes)
      end
    end

    context "#diff" do
      should "compare the version to the previous version by default" do
        assert_equal({ name: %w[test test], category: [Tag.categories.character, Tag.categories.character], is_deprecated: [false, true] }, @third.diff)
      end

      should "compare the version to the given version" do
        assert_equal([Tag.categories.general, Tag.categories.character], @third.diff(@first)[:category])
      end

      should "use nil for the old values of the first version" do
        assert_equal([nil, "test"], @first.diff[:name])
      end
    end

    context "#first_version?" do
      should "only be true for the first version" do
        assert_equal([true, false, false], [@first, @second, @third].map(&:first_version?))
      end
    end

    context "#revised?" do
      should "only be true for versions that were updated after they were created" do
        assert_equal(false, @third.revised?)

        @third.update!(updated_at: Time.zone.now)
        assert_equal(true, @third.revised?)
      end
    end

    context "#revert_to!" do
      should "restore the tag to the version and save it as a new version by the updater" do
        reverter = create(:user)
        @first.revert_to!(reverter)

        assert_equal(Tag.categories.general, @tag.reload.category)
        assert_equal(false, @tag.is_deprecated)
        assert_equal(4, @tag.versions.count)
        assert_equal(reverter, @tag.last_version.updater)
        assert_equal(@third, @tag.last_version.previous_version)
      end
    end

    context "#undo!" do
      should "do nothing for the first version" do
        @first.undo!(create(:user))

        assert_equal(Tag.categories.character, @tag.reload.category)
        assert_equal(3, @tag.versions.count)
      end
    end

    context "when the previous version is wrong" do
      should "not allow the previous version to be the same as or newer than the version" do
        assert_match(/must be before the current version \(id=/, assert_raises(RuntimeError) { @third.update!(previous_version: @third) }.message)
        assert_match(/must be before the current version \(updated_at=.*previous_version.created_at/, assert_raises(RuntimeError) { @third.reload.update!(updated_at: 1.month.ago) }.message)
      end

      should "not allow the previous version to belong to a different tag" do
        error = assert_raises(RuntimeError) { create(:tag_version, tag: create(:tag), previous_version: @third) }
        assert_match(/must belong to the same tag/, error.message)
      end

      should "not allow two versions to have the same previous version" do
        version = build(:tag_version, tag: @tag, previous_version: @second)

        assert_equal(false, version.valid?)
        assert_equal(["has already been taken"], version.errors[:previous_version_id])
      end
    end
  end
end
