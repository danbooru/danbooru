require "test_helper"

class RemoveImplicationCommandTest < ActiveSupport::TestCase
  setup do
    @admin = create(:admin_user)
    CurrentUser.user = @admin
  end

  teardown do
    CurrentUser.user = nil
  end

  context "the remove implication command" do
    context "on creation" do
      should "fail to validate if the implication isn't active" do
        create(:tag_implication, antecedent_name: "foo", consequent_name: "bar", status: "deleted")

        assert_invalid_bur(
          script: "remove implication foo -> bar",
          errors: ["Can't remove implication [[foo]] -> [[bar]] (implication doesn't exist)"],
        )
      end

      should "fail to validate if the implication doesn't already exist" do
        assert_invalid_bur(
          script: "remove implication foo -> bar",
          errors: ["Can't remove implication [[foo]] -> [[bar]] (implication doesn't exist)"],
        )
      end

      should "fail to validate if an earlier line already moved the implication to another tag" do
        create(:tag_implication, antecedent_name: "aaa", consequent_name: "xxx")

        assert_invalid_bur(
          script: "alias aaa -> bbb\nremove implication aaa -> xxx",
          errors: ["Can't remove implication [[aaa]] -> [[xxx]] (implication doesn't exist)"],
        )

        assert_equal(true, build(:bulk_update_request, script: "alias aaa -> bbb\nremove implication bbb -> xxx").valid?)
      end
    end

    context "on approval" do
      should "remove an implication" do
        create(:tag_implication, antecedent_name: "foo", consequent_name: "bar", status: "active")
        create_bur!("remove implication foo -> bar", @admin)

        @implication = TagImplication.find_by(antecedent_name: "foo", consequent_name: "bar")
        assert_equal(true, @implication.present?)
        assert_equal(true, @implication.deleted?)
      end

      should "allow reapproving a failed BUR when the implication has already been removed" do
        @implication = create(:tag_implication, antecedent_name: "foo", consequent_name: "bar")
        @bur = create(:bulk_update_request, script: "unimply foo -> bar", status: "failed")
        @implication.reject!

        @bur.approve!(@admin)
        perform_enqueued_jobs

        assert_equal(true, @implication.reload.deleted?)
        assert_equal("approved", @bur.reload.status)
      end
    end
  end
end
