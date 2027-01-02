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

      should "raise an error when trying to nuke a tag with a search operator" do
        assert_invalid_bur(
          script: "nuke ~foo",
          errors: ["Can't nuke {{~foo}} (must be a tag or a pool)"],
        )

        assert_invalid_bur(
          script: "nuke (foo)",
          errors: ["Can't nuke {{(foo)}} (must be a tag or a pool)"],
        )

        assert_invalid_bur(
          script: "nuke (/fb)",
          errors: ["Can't nuke {{(/fb)}} (must be a tag or a pool)"],
        )
      end

      should "raise an error when trying to nuke a pool with a search operator" do
        create(:pool, name: "cute_pool")

        assert_invalid_bur(
          script: "nuke ~pool:cute_pool",
          errors: ["Can't nuke {{~pool:cute_pool}} (must be a tag or a pool)"],
        )

        assert_invalid_bur(
          script: "nuke (pool:cute_pool)",
          errors: ["Can't nuke {{(pool:cute_pool)}} (must be a tag or a pool)"],
        )
      end
    end

    context "on approval" do
      should "remove tags" do
        @post = create(:post, tag_string: "foo bar")
        create_bur!("nuke bar", @admin)

        assert_equal("foo", @post.reload.tag_string)
        assert_equal(User.system, @post.versions.last.updater)
      end

      should "remove tags with parentheses in their name" do
        post = create(:post, tag_string: "foo_(bar) zzz")
        create_bur!("nuke foo_(bar)", @admin)

        assert_equal("zzz", post.reload.tag_string)
      end

      should "not allow abbreviations" do
        create(:tag, name: "foo_bar", post_count: 1)

        assert_invalid_bur(
          script: "nuke /fb",
          errors: ["Can't nuke {{/fb}} (use the full tag name instead of an abbreviation)"],
        )
      end

      should "nuke a tag from deleted posts too" do
        active_post = create(:post, tag_string: "foo zzz")
        deleted_post = create(:post, tag_string: "foo zzz", is_deleted: true)

        create_bur!("nuke foo", @admin)

        assert_equal("zzz", active_post.reload.tag_string)
        assert_equal("zzz", deleted_post.reload.tag_string)
      end

      should "remove implications" do
        @ti1 = create(:tag_implication, antecedent_name: "fly", consequent_name: "insect")
        @ti2 = create(:tag_implication, antecedent_name: "insect", consequent_name: "bug")
        create_bur!("nuke insect", @admin)

        assert_equal("deleted", @ti1.reload.status)
        assert_equal("deleted", @ti2.reload.status)
      end

      should "remove the implications of the aliased tag when nuking an alias" do
        create(:tag_alias, antecedent_name: "foo", consequent_name: "bar")
        @ti1 = create(:tag_implication, antecedent_name: "baz", consequent_name: "bar")
        @ti2 = create(:tag_implication, antecedent_name: "bar", consequent_name: "qux")
        @post = create(:post, tag_string: "baz")
        create_bur!("nuke foo", @admin)

        assert_equal("deleted", @ti1.reload.status)
        assert_equal("deleted", @ti2.reload.status)
        assert_equal("baz qux", @post.reload.tag_string)
      end

      should "nuke a tag typed with capital letters, and its implications" do
        implication = create(:tag_implication, antecedent_name: "child", consequent_name: "touhou")
        post1 = create(:post, tag_string: "foo touhou")
        post2 = create(:post, tag_string: "child touhou")
        create_bur!("nuke Touhou", @admin)

        assert_equal("deleted", implication.reload.status)
        assert_equal("foo", post1.reload.tag_string)
        assert_equal("child", post2.reload.tag_string)
      end

      should "remove pools by id" do
        @pool = create(:pool, id: 123)
        @post = create(:post, tag_string: "bar pool:123")
        create_bur!("nuke pool:123", @admin)

        assert_equal([], @pool.post_ids)
        assert_equal(User.system, @pool.versions.last.updater)
      end

      should "fail if the pool was renamed after approval" do
        pool = create(:pool, name: "cute_pool", post_ids: [create(:post).id])
        bur = assert_can_approve_bur("nuke pool:cute_pool", @admin)

        travel(1.second) { pool.update!(name: "other_pool") }

        error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
        assert_equal("Can't nuke {{pool:cute_pool}} (pool doesn't exist)", error.message)
        assert_equal("failed", bur.reload.status)
        assert_equal(false, pool.reload.is_deleted?)
      end

      should "fail if another pool was given the pool's name after approval" do
        pool = create(:pool, name: "cute_pool")
        other_post = create(:post)
        other_pool = create(:pool, name: "other_pool", post_ids: [other_post.id])
        bur = assert_can_approve_bur("nuke pool:cute_pool", @admin)

        travel(1.second) do
          pool.update!(name: "old_pool")
          other_pool.update!(name: "cute_pool")
        end

        error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
        assert_equal("{{pool:cute_pool}} was modified after approval", error.message)
        assert_equal("failed", bur.reload.status)
        assert_equal(false, other_pool.reload.is_deleted?)
        assert_equal([other_post.id], other_pool.post_ids)
      end

      should "finish when the request is rerun after the pool was already nuked" do
        pool = create(:pool, name: "cute_pool", post_ids: [create(:post).id])
        bur = assert_can_approve_bur("nuke pool:cute_pool\nupdate foo -> bar", @admin)
        post = create(:post, tag_string: "foo")

        travel(1.second) { pool.update!(is_deleted: true, post_ids: []) }
        bur.processor.process!

        assert_equal("approved", bur.reload.status)
        assert_equal(true, pool.reload.is_deleted?)
        assert_equal("bar foo", post.reload.tag_string)
      end

      should "remove pools when the pool: prefix is in capital letters" do
        pool = create(:pool, name: "asd", post_ids: [create(:post).id])
        create_bur!("nuke Pool:asd", @admin)

        assert_equal([], pool.reload.post_ids)
        assert_equal(true, pool.is_deleted?)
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
