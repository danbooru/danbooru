require "test_helper"

class MassUpdateCommandTest < ActiveSupport::TestCase
  setup do
    @admin = create(:admin_user)
    CurrentUser.user = @admin
  end

  teardown do
    CurrentUser.user = nil
  end

  context "the mass update command" do
    context "on creation" do
      should "not allow invalid searches in mass updates" do
        assert_invalid_bur(
          script: "mass update (foo -> bar",
          errors: ["Can't mass update {{(foo}} -> {{bar}} (the search {{(foo}} has a syntax error)"],
        )
      end

      should "not allow invalid metatag values in mass update searches" do
        assert_invalid_bur(
          script: "mass update -score:foo -> bar",
          errors: ["Can't mass update {{-score:foo}} -> [[bar]] ('foo' is not a valid integer)"],
        )
      end

      should "not allow disallowed metatags in mass update destinations" do
        assert_invalid_bur(
          script: "update xyz -> favgroup:xyz",
          errors: ["Can't mass update [[xyz]] -> {{favgroup:xyz}} ('favgroup:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -favgroup:xyz",
          errors: ["Can't mass update [[xyz]] -> {{-favgroup:xyz}} ('-favgroup:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> newfavgroup:xyz",
          errors: ["Can't mass update [[xyz]] -> {{newfavgroup:xyz}} ('newfavgroup:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> status:banned",
          errors: ["Can't mass update [[xyz]] -> {{status:banned}} ('status:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> score:5",
          errors: ["Can't mass update [[xyz]] -> {{score:5}} ('score:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -rating:s",
          errors: ["Can't mass update [[xyz]] -> {{-rating:s}} ('-rating:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -newpool:xyz",
          errors: ["Can't mass update [[xyz]] -> {{-newpool:xyz}} ('-newpool:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -newfavgroup:xyz",
          errors: ["Can't mass update [[xyz]] -> {{-newfavgroup:xyz}} ('-newfavgroup:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -char:",
          errors: ["Can't mass update [[xyz]] -> {{-char:}} ('-char:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -char:newfavgroup:xyz",
          errors: ["Can't mass update [[xyz]] -> {{-char:newfavgroup:xyz}} ('-newfavgroup:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -char:pool:xyz",
          errors: ["Can't mass update [[xyz]] -> {{-char:pool:xyz}} ('-pool:' metatag is not allowed)"],
        )
        assert_invalid_bur(
          script: "update xyz -> --pool:xyz",
          errors: ["Can't mass update [[xyz]] -> {{--pool:xyz}} ('--pool:' metatag is not allowed)"],
        )
      end

      should "not allow abbreviations" do
        create(:tag, name: "foo_bar", post_count: 1)

        assert_invalid_bur(
          script: "mass update /fb -> bbb",
          errors: ["Can't mass update {{/fb}} -> {{bbb}} (use the full tag name instead of the abbreviation {{/fb}})"],
        )
        assert_invalid_bur(
          script: "mass update aaa -> bbb -/fb",
          errors: ["Can't mass update {{aaa}} -> {{bbb -/fb}} (use the full tag name instead of the abbreviation {{/fb}})"],
        )
      end

      should "not allow unclosed quotes on metatags in mass update destinations" do
        assert_invalid_bur(
          script: 'update xyz -> pool:"foo',
          errors: ["Can't mass update [[xyz]] -> {{pool:\"foo}} ('pool:' metatag has an unclosed quote)"],
        )
        assert_invalid_bur(
          script: 'update xyz -> -pool:"foo',
          errors: ["Can't mass update [[xyz]] -> {{-pool:\"foo}} ('-pool:' metatag has an unclosed quote)"],
        )
        assert_invalid_bur(
          script: 'update xyz -> newpool:"foo',
          errors: ["Can't mass update [[xyz]] -> {{newpool:\"foo}} ('newpool:' metatag has an unclosed quote)"],
        )
        assert_invalid_bur(
          script: 'update xyz -> newfavgroup:"foo',
          errors: ["Can't mass update [[xyz]] -> {{newfavgroup:\"foo}} ('newfavgroup:' metatag has an unclosed quote)"],
        )
        assert_invalid_bur(
          script: 'update xyz -> char:"foo',
          errors: ["Can't mass update [[xyz]] -> {{char:\"foo}} ('char:' metatag has an unclosed quote)"],
        )
      end

      should "not allow searches for pools that don't exist" do
        create(:pool, name: "cute_pool")

        assert_invalid_bur(
          script: "update pool:nonexistent -> foo",
          errors: ["Can't mass update {{pool:nonexistent}} -> [[foo]] ({{pool:nonexistent}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update pool:cute_* -> foo",
          errors: ["Can't mass update {{pool:cute_*}} -> [[foo]] ({{pool:cute_*}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update pool:any -> foo",
          errors: ["Can't mass update {{pool:any}} -> [[foo]] ({{pool:any}} does not exist)"],
        )
      end

      should "not allow searches for favgroups that don't exist or aren't public" do
        private_favgroup = create(:favorite_group, creator: create(:gold_user), is_public: false)

        assert_invalid_bur(
          script: "update favgroup:any -> foo",
          errors: ["Can't mass update {{favgroup:any}} -> [[foo]] ({{favgroup:any}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update favgroup:#{private_favgroup.id} -> foo",
          errors: ["Can't mass update {{favgroup:#{private_favgroup.id}}} -> [[foo]] ({{favgroup:#{private_favgroup.id}}} does not exist)"],
        )
      end

      should "not allow searches for users that don't exist or favorites and votes that are private" do
        create(:user, name: "private_user", enable_private_favorites: true)

        assert_invalid_bur(
          script: "update bar -user:nobody -> foo",
          errors: ["Can't mass update {{bar -user:nobody}} -> [[foo]] ({{user:nobody}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update bar -fav:any -> foo",
          errors: ["Can't mass update {{bar -fav:any}} -> [[foo]] ({{fav:any}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update bar -fav:private_user -> foo",
          errors: ["Can't mass update {{bar -fav:private_user}} -> [[foo]] ({{fav:private_user}} is private)"],
        )
        assert_invalid_bur(
          script: "update bar -upvote:private_user -> foo",
          errors: ["Can't mass update {{bar -upvote:private_user}} -> [[foo]] ({{upvote:private_user}} is private)"],
        )
      end

      should "not allow searches that only some users can see the results of" do
        create(:user, name: "some_user")

        assert_invalid_bur(
          script: "update bar -downvote:some_user -> foo",
          errors: ["Can't mass update {{bar -downvote:some_user}} -> [[foo]] ('downvote:' metatag is not allowed in the search)"],
        )
        assert_invalid_bur(
          script: "update bar -downvote:any -> foo",
          errors: ["Can't mass update {{bar -downvote:any}} -> [[foo]] ('downvote:' metatag is not allowed in the search)"],
        )
        assert_invalid_bur(
          script: "update bar -search:all -> foo",
          errors: ["Can't mass update {{bar -search:all}} -> [[foo]] ('search:' metatag is not allowed in the search)"],
        )
        assert_invalid_bur(
          script: "update bar -flagger:some_user -> foo",
          errors: ["Can't mass update {{bar -flagger:some_user}} -> [[foo]] ({{flagger:some_user}} is private)"],
        )
        assert_invalid_bur(
          script: "update bar -disapproved:some_user -> foo",
          errors: ["Can't mass update {{bar -disapproved:some_user}} -> [[foo]] ({{disapproved:some_user}} is private)"],
        )
      end

      should "allow flagger: and disapproved: searches that don't name a user" do
        assert_equal(true, build(:bulk_update_request, script: "update bar -flagger:any -> foo").valid?)
        assert_equal(true, build(:bulk_update_request, script: "update bar -disapproved:Poor_Quality -> foo").valid?)
      end

      should "allow searches for users that exist" do
        create(:user, name: "Some_User")

        assert_equal(true, build(:bulk_update_request, script: "update user:some_user -> foo").valid?)
        assert_equal(true, build(:bulk_update_request, script: "update bar -fav:some_user -> foo").valid?)
        assert_equal(true, build(:bulk_update_request, script: "update approver:none -commenter:any -upvote:any -> foo").valid?)
      end

      should "not allow order, limit, or random metatags in mass update searches" do
        pool = create(:pool, name: "cute_pool")

        assert_invalid_bur(
          script: "update bar order:score -> foo",
          errors: ["Can't mass update {{bar order:score}} -> [[foo]] ('order:' metatag is not allowed in the search)"],
        )
        assert_invalid_bur(
          script: "update ordpool:#{pool.name} -> foo",
          errors: ["Can't mass update {{ordpool:#{pool.name}}} -> [[foo]] ('ordpool:' metatag is not allowed in the search)"],
        )
        assert_invalid_bur(
          script: "update bar limit:5 -> foo",
          errors: ["Can't mass update {{bar limit:5}} -> [[foo]] ('limit:' metatag is not allowed in the search)"],
        )
      end

      should "not allow adding posts to or removing posts from pools that don't exist" do
        create(:pool, name: "cute_pool")

        assert_invalid_bur(
          script: "update xyz -> pool:cute_*",
          errors: ["Can't mass update [[xyz]] -> {{pool:cute_*}} ({{pool:cute_*}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update xyz -> pool:none",
          errors: ["Can't mass update [[xyz]] -> {{pool:none}} ({{pool:none}} does not exist)"],
        )
        assert_invalid_bur(
          script: "update xyz -> newpool:cute_*",
          errors: ["Can't mass update [[xyz]] -> {{newpool:cute_*}} (pool names can't contain asterisks)"],
        )
      end

      should "not allow parent: values that aren't post IDs in mass update destinations" do
        assert_invalid_bur(
          script: "update xyz -> parent:123abc",
          errors: ["Can't mass update [[xyz]] -> {{parent:123abc}} (parent:123abc is not a valid post ID)"],
        )
        assert_invalid_bur(
          script: "update xyz -> -parent:none",
          errors: ["Can't mass update [[xyz]] -> {{-parent:none}} (-parent:none is not a valid post ID)"],
        )
        assert_equal(true, build(:bulk_update_request, script: "update xyz -> parent:none").valid?)
      end

      should "not allow too many metatags in mass update destinations" do
        stub_const(Post, :MAX_METATAGS, 2) do
          assert_invalid_bur(
            script: "update xyz -> child:1 child:2 child:3",
            errors: ["Can't mass update [[xyz]] -> {{child:1 child:2 child:3}} (can't use more than 2 metatags like pool: or child: in one update)"],
          )
          assert_equal(true, build(:bulk_update_request, script: "update xyz -> child:1 child:2").valid?)
        end
      end

      should "allow searches for pools and favgroups that exist" do
        pool = create(:pool, name: "Cute_Pool")
        favgroup = create(:favorite_group)

        assert_equal(true, build(:bulk_update_request, script: "update pool:cute_pool -> foo").valid?)
        assert_equal(true, build(:bulk_update_request, script: "update pool:#{pool.id} -> foo").valid?)
        assert_equal(true, build(:bulk_update_request, script: "update bar -pool:cute_pool -> foo").valid?)
        assert_equal(true, build(:bulk_update_request, script: "update favgroup:#{favgroup.id} -> foo").valid?)
      end

      should "not allow changing the pool being searched" do
        pool = create(:pool, name: "cute_pool")

        assert_invalid_bur(
          script: "update pool:cute_pool -> -pool:#{pool.id}",
          errors: ["Can't mass update {{pool:cute_pool}} -> {{-pool:#{pool.id}}} (can't change the pool being searched; use convert instead to move a pool to a tag)"],
        )
      end

      should "allow safe post-edit metatags and regular tags with colons in mass update destinations" do
        create(:pool, name: "foo")
        create(:pool, name: "bar")

        assert_equal(true, build(:bulk_update_request, script: "update xyz -> rating:s source:https://example.com pool:foo -pool:bar newpool:baz parent:1 -parent:2 child:3 -child:4 char:a -char:b re:zero").valid?)
      end

      should "render simple tags as wiki links in dtext" do
        @bur = build(:bulk_update_request, script: "mass update bunny_ears -> rabbit_ears")
        create(:tag_alias, consequent_name: "bunny_ears", antecedent_name: "rabbit_ears")

        assert_equal("mass update [[bunny_ears]] -> [[rabbit_ears]]", @bur.processor.to_dtext)
      end

      should "link tags with category prefixes to the tag's wiki in dtext" do
        @bur = build(:bulk_update_request, script: "mass update aaa -> char:bbb")

        assert_equal("mass update [[aaa]] -> [[bbb|char:bbb]]", @bur.processor.to_dtext)
      end

      should "render complex queries as search links in dtext" do
        @bur = build(:bulk_update_request, script: "mass update source:imageboard -> source:Imageboard")

        assert_equal("mass update {{source:imageboard}} -> {{source:Imageboard}}", @bur.processor.to_dtext)
      end

      should "strip category prefixes from tags in the list of affected tags" do
        @bur = create(:bulk_update_request, script: "mass update aaa -> char:bbb ccc -ddd COPY:Eee rating:s")

        assert_equal(%w[aaa bbb ccc ddd eee], @bur.tags)
      end

      should "simulate category changes for subsequent lines without modifying the database or cache" do
        existing_tag = create(:tag, name: "existing_tag", category: Tag.categories.general, post_count: 10)
        create(:tag, name: "char_tag", category: Tag.categories.character, post_count: 10)
        create(:wiki_page, title: "existing_tag")
        create(:wiki_page, title: "char_tag")
        seq_before = Tag.connection.select_value("SELECT last_value FROM tags_id_seq")

        %i[write write_multi delete delete_multi increment decrement].each { |method| Rails.cache.expects(method).never }
        assert_no_enqueued_jobs do
          bur = build(:bulk_update_request, script: "mass update aaa -> char:existing_tag char:new_tag char:new_tag2\nimply existing_tag -> char_tag\ncategory new_tag -> copyright\ncategory new_tag2 -> meta")
          assert_equal(true, bur.valid?, bur.errors.full_messages.join(", "))
        end

        assert_equal(seq_before, Tag.connection.select_value("SELECT last_value FROM tags_id_seq"))
        assert_equal(true, existing_tag.reload.general?)
        assert_nil(Tag.find_by_name("new_tag"))
        assert_nil(Tag.find_by_name("new_tag2"))
      end

      should "safely ignore empty, invalid, or oversized tag names when simulating category changes" do
        bur = build(:bulk_update_request, script: "mass update aaa -> char: char:foo,bar char:#{"a" * 3000}")

        assert_equal(true, bur.valid?, bur.errors.full_messages.join(", "))
        assert_nil(Tag.find_by_name(""))
        assert_nil(Tag.find_by_name("foo,bar"))
      end

      should "reject a quoted value that contains an arrow instead of searching for part of the value" do
        create(:pool, name: "foo -> bar")

        assert_invalid_bur(
          script: 'mass update pool:"foo -> bar" -> xxx',
          errors: ['Can\'t mass update {{pool:"foo}} -> {{bar" -> xxx}} (the search {{pool:"foo}} has a syntax error)'],
        )
        assert_invalid_bur(
          script: 'mass update source:"foo -> bar" -> xxx',
          errors: ['Can\'t mass update {{source:"foo}} -> {{bar" -> xxx}} (the search {{source:"foo}} has a syntax error)'],
        )
      end
    end

    context "on approval" do
      should "update the tags" do
        @post = create(:post, tag_string: "foo")
        create_bur!("mass update foo -> bar baz", @admin)

        assert_equal("bar baz foo", @post.reload.tag_string)
        assert_equal(User.system, @post.versions.last.updater)
      end

      should "create new tags and update each post once" do
        posts = create_list(:post, 3, tag_string: "foo")
        create_bur!("mass update foo -> char:new_char new_cosplay_(cosplay)", @admin)

        assert_equal(Tag.categories.character, Tag.find_by_name("new_char").category)
        assert_equal(Tag.categories.character, Tag.find_by_name("new_cosplay").category)
        posts.each do |post|
          assert_equal("cosplay foo new_char new_cosplay new_cosplay_(cosplay)", post.reload.tag_string)
          assert_equal(2, post.versions.count)
        end
      end

      should "update posts that already have the maximum number of tags" do
        stub_const(Post, :MAX_TAG_COUNT, 3) do
          @post = create(:post, tag_string: "a b foo")
          create_bur!("mass update foo -> bar", @admin)

          assert_equal("a b bar foo", @post.reload.tag_string)
        end
      end

      should "fail if the first post can't be updated" do
        parent = create(:post, tag_string: "foo")
        child = create(:post, tag_string: "foo")
        bur = assert_can_approve_bur("mass update foo -> parent:#{parent.id} new_tag", @admin)

        error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
        assert_equal("post ##{parent.id} couldn't be updated: Post cannot have itself as a parent", error.message)
        assert_equal("failed", bur.reload.status)
        assert_nil(child.reload.parent_id)
        assert_equal("foo", child.tag_string)
      end

      should "be case-sensitive" do
        @post = create(:post, source: "imageboard")
        create_bur!("mass update source:imageboard -> source:Imageboard", @admin)

        assert_equal("Imageboard", @post.reload.source)
      end

      should "work for a pool with an arrow in its name when the name is written without spaces" do
        post = create(:post, tag_string: "aaa")
        create(:pool, name: "foo -> bar", post_ids: [post.id])
        create_bur!("mass update pool:foo_->_bar -> xxx", @admin)

        assert_equal("aaa xxx", post.reload.tag_string)
      end

      should "update deleted posts in a mass update" do
        post = create(:post, tag_string: "aaa", is_deleted: true)

        create_bur!("mass update aaa -> bbb", @admin)

        assert_equal("aaa bbb", post.reload.tag_string)
      end

      context "with a pool" do
        setup do
          @post1 = create(:post, tag_string: "bar")
          @post2 = create(:post, tag_string: "bar")
          @pool = create(:pool, name: "cute_pool", post_ids: [@post1.id])
        end

        should "fail if a referenced pool or favgroup was modified after approval" do
          favgroup = create(:favorite_group, post_ids: [@post1.id])
          pool_bur = assert_can_approve_bur("update pool:cute_pool -> foo", @admin)
          favgroup_bur = assert_can_approve_bur("update favgroup:#{favgroup.id} -> baz", @admin)

          travel 1.second do
            @pool.update!(post_ids: [@post2.id])
            favgroup.update!(post_ids: [@post2.id])
          end

          pool_error = assert_raises(BulkUpdateRequest::Processor::Error) { pool_bur.processor.process! }
          assert_equal("{{pool:#{@pool.id}}} was modified after approval", pool_error.message)
          assert_equal("failed", pool_bur.reload.status)

          favgroup_error = assert_raises(BulkUpdateRequest::Processor::Error) { favgroup_bur.processor.process! }
          assert_equal("{{favgroup:#{favgroup.id}}} was modified after approval", favgroup_error.message)
          assert_equal("failed", favgroup_bur.reload.status)

          assert_equal("bar", @post1.reload.tag_string)
          assert_equal("bar", @post2.reload.tag_string)
        end

        should "fail if the pool being changed was modified after approval" do
          post = create(:post, tag_string: "foo")
          add_bur = assert_can_approve_bur("update foo -> pool:cute_pool", @admin)
          travel(1.second) { @pool.update!(description: "changed") }

          error = assert_raises(BulkUpdateRequest::Processor::Error) { add_bur.processor.process! }
          assert_equal("{{pool:cute_pool}} was modified after approval", error.message)
          assert_equal("failed", add_bur.reload.status)

          # Approved after the first change, so that only the second change makes it fail.
          remove_bur = travel(2.seconds) { assert_can_approve_bur("update bar -> -pool:cute_pool", @admin) }
          travel(3.seconds) { @pool.update!(description: "changed again") }

          error = assert_raises(BulkUpdateRequest::Processor::Error) { remove_bur.processor.process! }
          assert_equal("{{-pool:cute_pool}} was modified after approval", error.message)
          assert_equal("failed", remove_bur.reload.status)

          assert_equal([@post1.id], @pool.reload.post_ids)
          assert_equal("foo", post.reload.tag_string)
        end

        should "fail if the pool being changed was renamed after approval" do
          create(:post, tag_string: "foo")
          bur = assert_can_approve_bur("update foo -> pool:cute_pool", @admin)
          travel(1.second) { @pool.update!(name: "other_pool") }

          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{pool:cute_pool}} does not exist", error.message)
          assert_equal("failed", bur.reload.status)
          assert_equal([@post1.id], @pool.reload.post_ids)
        end

        should "fail if a pool used with newpool: was modified after approval" do
          create(:post, tag_string: "foo")
          bur = assert_can_approve_bur("update foo -> newpool:new_pool", @admin)
          travel(1.second) { @pool.update!(name: "new_pool") }

          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{newpool:new_pool}} was modified after approval", error.message)
          assert_equal("failed", bur.reload.status)
          assert_equal([@post1.id], @pool.reload.post_ids)
        end

        should "add several posts to a pool, or remove several posts from it" do
          create_bur!("update bar -> pool:cute_pool", @admin)
          assert_equal([@post1.id, @post2.id], @pool.reload.post_ids)

          create_bur!("update bar -> -pool:cute_pool", @admin)
          assert_equal([], @pool.reload.post_ids)
        end

        should "keep changing the same pool if it's renamed during the update" do
          bur = assert_can_approve_bur("update bar -> pool:cute_pool source:\"some \\\"quoted\\\" source\" -baz", @admin)

          # Simulate a user renaming the pool right after the first post is updated.
          update_post = BulkUpdateRequest::Command::MassUpdate.method(:update_post)
          BulkUpdateRequest::Command::MassUpdate.stubs(:update_post).with do |post, tags|
            update_post.call(post, tags)
            @pool.update!(name: "other_pool")
          end.returns(true)
          bur.processor.process!

          assert_equal("approved", bur.reload.status)
          assert_equal([@post1.id, @post2.id], @pool.reload.post_ids)
          assert_equal("some \"quoted\" source", @post1.reload.source)
        end

        should "fail if a pool or favgroup in the search can't be found anymore" do
          bur = assert_can_approve_bur("update pool:cute_pool -> foo", @admin)
          @pool.update!(name: "other_pool")
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{pool:cute_pool}} does not exist", error.message)
          assert_equal("failed", bur.reload.status)

          bur = assert_can_approve_bur("update bar -pool:other_pool -> foo", @admin)
          @pool.update!(name: "another_pool")
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{pool:other_pool}} does not exist", error.message)
          assert_equal("failed", bur.reload.status)

          favgroup = create(:favorite_group, post_ids: [@post1.id])
          bur = assert_can_approve_bur("update bar -favgroup:#{favgroup.id} -> foo", @admin)
          favgroup.destroy!
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{favgroup:#{favgroup.id}}} does not exist", error.message)
          assert_equal("failed", bur.reload.status)

          assert_equal("bar", @post1.reload.tag_string)
          assert_equal("bar", @post2.reload.tag_string)
        end

        should "fail if a user in the search was renamed or made their favorites and votes private after approval" do
          user = create(:gold_user, name: "some_user")

          bur = assert_can_approve_bur("update bar -user:some_user -> foo", @admin)
          user.update!(name: "other_user")
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{user:some_user}} does not exist", error.message)
          assert_equal("failed", bur.reload.status)

          bur = assert_can_approve_bur("update bar -fav:other_user -> foo", @admin)
          user.update!(enable_private_favorites: true)
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{fav:other_user}} is private", error.message)
          assert_equal("failed", bur.reload.status)

          user.update!(enable_private_favorites: false)
          bur = assert_can_approve_bur("update bar -upvote:other_user -> foo", @admin)
          user.update!(enable_private_favorites: true)
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
          assert_equal("{{upvote:other_user}} is private", error.message)
          assert_equal("failed", bur.reload.status)

          assert_equal("bar", @post1.reload.tag_string)
          assert_equal("bar", @post2.reload.tag_string)
        end

        should "fail if the pool being searched is renamed right after it's looked up" do
          bur = assert_can_approve_bur("update pool:cute_pool -> foo", @admin)

          Pool.stubs(:find_by_name).with { travel(1.second) { @pool.update!(name: "other_pool") } }.returns(@pool)
          error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }

          assert_equal("{{pool:#{@pool.id}}} was modified after approval", error.message)
          assert_equal("failed", bur.reload.status)
          assert_equal("bar", @post1.reload.tag_string)
        end

        should "add posts to a pool created by an earlier line" do
          foo_post = create(:post, tag_string: "foo")
          baz_post = create(:post, tag_string: "baz")
          create_bur!("update foo -> newpool:new_pool\nupdate baz -> newpool:new_pool", @admin)

          assert_equal([foo_post.id, baz_post.id], Pool.find_by_name("new_pool").post_ids)
        end

        should "compare against the approval time when processing a BUR that isn't marked as processing" do
          bur = assert_can_approve_bur("update pool:cute_pool -> foo", @admin)
          bur.update!(status: "failed")
          travel(1.second) { @pool.update!(description: "changed") }

          travel(2.seconds) do
            error = assert_raises(BulkUpdateRequest::Processor::Error) { bur.processor.process! }
            assert_equal("{{pool:#{@pool.id}}} was modified after approval", error.message)
          end
          assert_equal("bar", @post1.reload.tag_string)
        end

        should "fail if the pool was modified while the query cache is enabled" do
          bur = assert_can_approve_bur("update pool:#{@pool.id} -> foo", @admin)

          # Simulate another process editing the pool after it's looked up. Uses raw SQL because saving it would clear the cache.
          PostEdit.any_instance.stubs(:normalized_tag_string).with do
            Pool.connection.raw_connection.exec("UPDATE pools SET post_ids = '{#{@post1.id},#{@post2.id}}', updated_at = updated_at + interval '1 hour' WHERE id = #{@pool.id}")
          end.returns("foo")
          error = assert_raises(BulkUpdateRequest::Processor::Error) { Pool.cache { bur.processor.process! } }

          assert_equal("{{pool:#{@pool.id}}} was modified after approval", error.message)
          assert_equal("failed", bur.reload.status)
          assert_equal("bar", @post1.reload.tag_string)
          assert_equal("bar", @post2.reload.tag_string)
        end

        should "not update posts added to the pool after the pool was checked" do
          bur = assert_can_approve_bur("update pool:cute_pool -> foo", @admin)

          # Simulate a user adding a post to the pool at the second check, which is after the posts have been found.
          checks = 0
          BulkUpdateRequest::Command::MassUpdate.stubs(:validate_unmodified!).with do
            checks += 1
            @pool.update!(post_ids: [@post1.id, @post2.id]) if checks == 2
            true
          end
          bur.processor.process!

          assert_equal("approved", bur.reload.status)
          assert_equal("bar foo", @post1.reload.tag_string)
          assert_equal("bar", @post2.reload.tag_string)
        end

        should "update a pool whose posts were retagged by an earlier line" do
          @pool.update!(description: "no links")
          create_bur!("rename bar -> zzz\nupdate pool:cute_pool -> newtag", @admin)

          assert_equal("newtag zzz", @post1.reload.tag_string)
        end
      end

      context "by a moderator" do
        setup do
          @mod = create(:mod_user)
          @post = create(:post, tag_string: "bar")
        end

        should "allow adding a tag to a list of post IDs" do
          other_post = create(:post, tag_string: "bar")
          unchanged_post = create(:post, tag_string: "bar")
          create(:tag, name: "large_tag", post_count: Tag::SMALL_TAG_THRESHOLD + 1)

          create_bur!("mass update id:#{@post.id},#{other_post.id} -> large_tag", @mod)

          assert_equal("bar large_tag", @post.reload.tag_string)
          assert_equal("bar large_tag", other_post.reload.tag_string)
          assert_equal("bar", unchanged_post.reload.tag_string)
        end

        should "allow adding a tag with a category prefix to a list of post IDs" do
          create_bur!("mass update id:#{@post.id} -> char:new_char", @mod)

          assert_equal("bar new_char", @post.reload.tag_string)
          assert_equal(true, Tag.find_by_name("new_char").character?)
        end

        should "not allow changing a large tag's category through a list of post IDs" do
          create(:tag, name: "large_tag", category: Tag.categories.general, post_count: Tag::SMALL_TAG_THRESHOLD + 1)

          bur = assert_cannot_approve_bur("mass update id:#{@post.id} -> char:large_tag", @mod, "Can't approve mass update {{id:#{@post.id}}} -> [[large_tag|char:large_tag]] (requires Admin)")
          assert_can_approve_bur(bur, @admin)
        end

        should "not allow approving other mass updates" do
          too_many_ids = (1..(Tag::SMALL_TAG_THRESHOLD + 1)).to_a.join(",")

          assert_cannot_approve_bur("mass update bar -> foo", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{@post.id} bar -> foo", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update -id:#{@post.id} -> foo", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:>#{@post.id} -> foo", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{@post.id}..#{@post.id + 10} -> foo", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{too_many_ids} -> foo", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{@post.id} -> foo baz", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{@post.id} -> -bar", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{@post.id} -> rating:e", @mod, /requires Admin/)
          assert_cannot_approve_bur("mass update id:#{@post.id} -> parent:#{@post.id}", @mod, /requires Admin/)
        end
      end
    end
  end
end
