require "test_helper"

class NukeCommandTest < ActiveSupport::TestCase
  setup do
    @admin = create(:admin_user)
    CurrentUser.user = @admin
  end

  teardown do
    CurrentUser.user = nil
  end

  context "the nuke command" do
    context "on creation" do
      should "raise an error when trying to nuke a pool that doesn't exist (by name)" do
        assert_invalid_bur(
          script: "nuke pool:mario_quest",
          errors: ["Can't nuke {{pool:mario_quest}} (pool doesn't exist)"],
        )
      end

      should "raise an error when trying to nuke a pool that doesn't exist (by ID)" do
        assert_invalid_bur(
          script: "nuke pool:12345678",
          errors: ["Can't nuke {{pool:12345678}} (pool doesn't exist)"],
        )
      end

      should "raise an error when trying to nuke a wildcard pool" do
        create(:pool, name: "cute_pool")

        assert_invalid_bur(
          script: "nuke pool:cute_*",
          errors: ["Can't nuke {{pool:cute_*}} (pool doesn't exist)"],
        )
      end

      should "raise an error when trying to nuke something that isn't a tag or a pool" do
        assert_invalid_bur(
          script: "nuke cute_*",
          errors: ["Can't nuke {{cute_*}} (must be a tag or a pool)"],
        )

        assert_invalid_bur(
          script: "nuke rating:g",
          errors: ["Can't nuke {{rating:g}} (must be a tag or a pool)"],
        )
      end

      should "raise an error when a later line removes an implication already removed by the nuke" do
        create(:tag_implication, antecedent_name: "fly", consequent_name: "insect")

        assert_invalid_bur(
          script: "nuke insect\nremove implication fly -> insect",
          errors: ["Can't remove implication [[fly]] -> [[insect]] (implication doesn't exist)"],
        )

        assert_equal(true, build(:bulk_update_request, script: "remove implication fly -> insect\nnuke insect").valid?)
      end
    end

    context "on approval" do
      should "remove tags" do
        @post = create(:post, tag_string: "foo bar")
        create_bur!("nuke bar", @admin)

        assert_equal("foo", @post.reload.tag_string)
        assert_equal(User.system, @post.versions.last.updater)
      end

      should "remove implications" do
        @ti1 = create(:tag_implication, antecedent_name: "fly", consequent_name: "insect")
        @ti2 = create(:tag_implication, antecedent_name: "insect", consequent_name: "bug")
        create_bur!("nuke insect", @admin)

        assert_equal("deleted", @ti1.reload.status)
        assert_equal("deleted", @ti2.reload.status)
      end

      should "allow implying tags that were only linked by the nuked tag's implications" do
        create(:tag_implication, antecedent_name: "fly", consequent_name: "insect")
        create(:tag_implication, antecedent_name: "insect", consequent_name: "bug")
        create_bur!("nuke insect\nimply fly -> bug", @admin)

        assert_equal(true, TagImplication.active.exists?(antecedent_name: "fly", consequent_name: "bug"))
      end

      should "allow aliasing or renaming tags that were only linked by the nuked tag's implications" do
        create(:tag_implication, antecedent_name: "fly", consequent_name: "insect")
        create(:tag_implication, antecedent_name: "insect", consequent_name: "bug")
        create_bur!("nuke insect\nalias fly -> bug", @admin)

        assert_equal(true, TagAlias.active.exists?(antecedent_name: "fly", consequent_name: "bug"))

        create(:tag_implication, antecedent_name: "kitten", consequent_name: "cat")
        create(:tag_implication, antecedent_name: "cat", consequent_name: "animal")
        create_bur!("nuke cat\nrename kitten -> animal", @admin)
      end

      should "remove pools by id" do
        @pool = create(:pool, id: 123)
        @post = create(:post, tag_string: "bar pool:123")
        create_bur!("nuke pool:123", @admin)

        assert_equal([], @pool.post_ids)
        assert_equal(User.system, @pool.versions.last.updater)
      end

      should "remove pools by name" do
        @pool = create(:pool, name: "asd")
        @post = create(:post, tag_string: "bar pool:asd")
        create_bur!("nuke pool:asd", @admin)

        assert_equal([], @pool.post_ids)
        assert_equal(User.system, @pool.versions.last.updater)
      end
    end
  end
end
