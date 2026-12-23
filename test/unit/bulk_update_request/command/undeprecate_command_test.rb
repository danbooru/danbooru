require "test_helper"

class UndeprecateCommandTest < ActiveSupport::TestCase
  setup do
    @admin = create(:admin_user)
    CurrentUser.user = @admin
  end

  teardown do
    CurrentUser.user = nil
  end

  context "the undeprecate command" do
    context "on creation" do
      should "fail if the tag doesn't exist" do
        assert_invalid_bur(
          script: "undeprecate silver_hair",
          errors: ["Can't undeprecate [[silver_hair]] (tag doesn't exist)"],
        )
      end

      should "fail if the tag is not deprecated" do
        create(:tag, name: "silver_hair")

        assert_invalid_bur(
          script: "undeprecate silver_hair",
          errors: ["Can't undeprecate [[silver_hair]] (tag is not deprecated)"],
        )
      end
    end

    context "on approval" do
      should "undeprecate the tag" do
        @tag = create(:tag, name: "silver_hair", is_deprecated: true)
        create_bur!("undeprecate silver_hair", @admin)

        assert_equal(false, @tag.reload.is_deprecated?)
      end
    end
  end
end
