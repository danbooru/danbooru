require "test_helper"

class BulkUpdateRequestTest < ActiveSupport::TestCase
  context "for a bulk update request," do
    setup do
      @admin = create(:admin_user)
      CurrentUser.user = @admin
    end

    teardown do
      CurrentUser.user = nil
    end

    context "during validation" do
      subject { build(:bulk_update_request) }

      should define_enum_for(:status).backed_by_column_of_type(:string).with_default(:pending)

      context "of the title" do
        should allow_value("test").for(:title)
        should_not allow_value("").for(:title)
        should_not allow_value(" ").for(:title)
        should_not allow_value("x" * 201).for(:title)
      end

      context "of the reason" do
        should allow_value("test").for(:reason)
        should allow_value("nuke fumimi").for(:reason)
        should_not allow_value("").for(:reason)
        should_not allow_value(" ").for(:reason)
        should_not allow_value("x" * 20_001).for(:reason)

        should allow_value((["!post #1"] * 5).join("\n")).for(:reason)
        should_not allow_value((["!post #1"] * 10).join("\n")).for(:reason)

        should allow_value("[bur:1]\n[ta:2]").for(:reason)
        should_not allow_value("[bur:1]\n[ta:2]\n[ti:3]").for(:reason).with_message("can't include more than 2 [bur], [ta], or [ti] embeds")

        should_not allow_value((0..ForumPost::MAX_LINKS).map { "[[tag_#{it}]]" }.join(" ")).for(:reason).with_message("can't include more than #{ForumPost::MAX_LINKS} links")
        should_not allow_value("https://www.example.com/#{"a" * 3000}").for(:reason).with_message("can't include links longer than 2048 bytes")
      end

      context "of the script" do
        should_not allow_value(nil).for(:script).with_message("can't be blank")
        should_not allow_value("").for(:script)
        should_not allow_value("x" * 20_001).for(:script)
      end

      context "of an existing request" do
        subject { create(:bulk_update_request) }

        should_not allow_value(nil).for(:script).with_message("can't be blank")
      end
    end

    should "not allow unknown statuses" do
      assert_raises(ArgumentError) { build(:bulk_update_request).status = "bogus" }
    end

    should "ignore tag type prefixes when listing the tags in the script" do
      bur = create(:bulk_update_request, script: "mass update aaa -> artist:bbb")
      assert_equal(%w[aaa bbb], bur.tags)
    end

    context "when approving a BUR" do
      context "with small and large tags" do
        setup do
          @mod = create(:mod_user)
          create(:tag, name: "gen1a", category: Tag.categories.general, post_count: 10)
          create(:tag, name: "gen1b", category: Tag.categories.general, post_count: 1000)
          create(:tag, name: "gen1c", category: Tag.categories.general, post_count: 5)
          create(:wiki_page, title: "gen1a")
          create(:wiki_page, title: "gen1c")
        end

        should "not change anything in the database or the cache if the approver doesn't have the level to approve it" do
          bur = create(:bulk_update_request, script: "imply gen1a -> gen1c\ncategory gen1a -> character\nalias gen1a -> gen1b")

          table_counts = -> { ApplicationRecord.connection.tables.index_with { |table| ApplicationRecord.connection.select_value("SELECT COUNT(*) FROM #{table}") } }
          rows = -> { [Tag.order(:id).map(&:attributes), BulkUpdateRequest.order(:id).map(&:attributes), ForumTopic.order(:id).map(&:attributes), ForumPost.order(:id).map(&:attributes)] }
          counts_before = table_counts.call
          rows_before = rows.call

          # Simulated lines are rolled back in the database, but cache writes aren't (see 9ff162afe).
          %i[write write_multi delete delete_multi increment decrement].each { |method| Rails.cache.expects(method).never }
          assert_no_enqueued_jobs { assert_cannot_approve_bur(bur, @mod, "Can't approve create alias [[gen1a]] -> [[gen1b]] (requires Admin)") }

          assert_equal(counts_before, table_counts.call)
          assert_equal(rows_before, rows.call)
        end

        context "while another BUR with the same tags is still processing" do
          setup do
            @alias = create(:bulk_update_request, script: "alias gen1a -> gen1b")
            @imply = assert_can_approve_bur("imply gen1a -> gen1c", @mod)
          end

          should "not let a mod approve it" do
            @alias.approve!(@mod)

            assert_includes(@alias.errors.full_messages, "Can't approve this request while BUR ##{@imply.id} is still being processed")
            assert_equal("pending", @alias.reload.status)

            perform_enqueued_jobs
            assert_equal(false, TagImplication.active.exists?(antecedent_name: "gen1b", consequent_name: "gen1c"))
          end

          should "not let an admin approve it" do
            @alias.approve!(@admin)

            assert_includes(@alias.errors.full_messages, "Can't approve this request while BUR ##{@imply.id} is still being processed")
            assert_equal("pending", @alias.reload.status)
          end

          should "not let a mod approve an alias while another BUR changing the old tag's cosplay tag is processing" do
            bur = create(:bulk_update_request, script: "alias gen2a -> gen2b")
            processing = assert_can_approve_bur("imply gen2a_(cosplay) -> gen2c", @mod)

            bur.approve!(@mod)

            assert_includes(bur.errors.full_messages, "Can't approve this request while BUR ##{processing.id} is still being processed")
            assert_equal("pending", bur.reload.status)
          end

          should "not let a mod approve a BUR changing a cosplay tag while an alias of its base tag is processing" do
            processing = assert_can_approve_bur("alias gen3a -> gen3b", @mod)
            bur = create(:bulk_update_request, script: "imply gen3a_(cosplay) -> gen3c")

            bur.approve!(@mod)

            assert_includes(bur.errors.full_messages, "Can't approve this request while BUR ##{processing.id} is still being processed")
            assert_equal("pending", bur.reload.status)
          end

          should "let a mod approve an implication while an implication on its cosplay tag is processing" do
            assert_can_approve_bur("imply gen4a_(cosplay) -> gen4c", @mod)
            assert_can_approve_bur("imply gen4a -> gen4d", @mod)
          end

          should "let a mod approve an implication on a cosplay tag while an implication on its base tag is processing" do
            assert_can_approve_bur("imply gen5a -> gen5d", @mod)
            assert_can_approve_bur("imply gen5a_(cosplay) -> gen5c", @mod)
          end

          should "let a mod approve it once the other BUR is processed" do
            perform_enqueued_jobs
            assert_cannot_approve_bur(@alias, @mod, "Can't approve create alias [[gen1a]] -> [[gen1b]] ([[gen1a]] has implications; requires Admin)")
            assert_not_includes(@alias.errors.full_messages, "Can't approve this request while BUR ##{@imply.id} is still being processed")
          end
        end
      end

      context "while another BUR with the same pool is still processing" do
        setup do
          @pool = create(:pool, name: "cute_pool")
          @other_pool = create(:pool, name: "other_pool")
        end

        should "not allow approving a BUR that searches a pool another BUR searches" do
          processing = assert_can_approve_bur("update pool:cute_pool -> foo", @admin)
          bur = create(:bulk_update_request, script: "convert pool:#{@pool.id} -> cute")

          bur.approve!(@admin)

          assert_includes(bur.errors.full_messages, "Can't approve this request while BUR ##{processing.id} is still being processed")
          assert_equal("pending", bur.reload.status)
        end

        should "not allow approving a BUR that searches a pool another BUR adds posts to" do
          processing = assert_can_approve_bur("update bar -> pool:cute_pool", @admin)
          bur = create(:bulk_update_request, script: "update pool:cute_pool -> foo")

          bur.approve!(@admin)

          assert_includes(bur.errors.full_messages, "Can't approve this request while BUR ##{processing.id} is still being processed")
          assert_equal("pending", bur.reload.status)
        end

        should "allow approving a BUR that uses a different pool" do
          assert_can_approve_bur("update pool:other_pool -> foo", @admin)
          assert_can_approve_bur("update pool:cute_pool -> baz", @admin)
        end
      end

      context "that has both implications and unimplications" do
        should "process them sequentially" do
          create_bur!("imply foo -> bar\nunimply foo -> bar", @admin)

          @ti = TagImplication.find_by(antecedent_name: "foo", consequent_name: "bar")
          assert_equal(true, @ti.present?)
          assert_equal(true, @ti.deleted?)
        end

        should "allow the flattening of an implication tree, ie (a -> b -> c) to (a -> c)" do
          @ti1 = create(:tag_implication, antecedent_name: "character_(costume)_(swimsuit)_(fate)", consequent_name: "character_(costume)_(fate)")
          @ti2 = create(:tag_implication, antecedent_name: "character_(costume)_(fate)", consequent_name: "character_(fate)")

          @script = <<~EOS
            unimply character_(costume)_(swimsuit)_(fate) -> character_(costume)_(fate)
            imply character_(costume)_(swimsuit)_(fate) -> character_(fate)
          EOS
          @bur = build(:bulk_update_request, script: @script)

          assert_equal(true, @bur.valid?)
          @bur.approve!(@admin)
          assert_equal("processing", @bur.reload.status)

          perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob)
          assert_equal("approved", @bur.reload.status)

          assert_equal(true, @ti1.reload.deleted?)

          @ti = TagImplication.find_by(antecedent_name: "character_(costume)_(swimsuit)_(fate)", consequent_name: "character_(fate)")
          assert_equal(true, @ti.active?)
        end
      end

      context "that contains a mass update followed by an alias" do
        should "make the alias take effect after the mass update" do
          @p1 = create(:post, tag_string: "maid_dress")
          @p2 = create(:post, tag_string: "maid")

          create_bur!("mass update maid_dress -> maid dress\nalias maid_dress -> maid", @admin)

          assert_equal("dress maid", @p1.reload.tag_string)
          assert_equal("maid", @p2.reload.tag_string)
        end
      end

      context "that reverses an alias by removing and recreating it" do
        should "not fail with an alias conflict" do
          @ta = create(:tag_alias, antecedent_name: "rabbit", consequent_name: "bunny")
          create_bur!("unalias rabbit -> bunny\nalias bunny -> rabbit", @admin)

          assert_equal("deleted", @ta.reload.status)
          assert_equal("active", TagAlias.find_by(antecedent_name: "bunny", consequent_name: "rabbit").status)
        end
      end
    end

    context "when validating a script" do
      context "an unparseable script" do
        should "fail validation" do
          @script = <<~EOS
            create alias aaa -> 000
            create alias bbb > 111
            create alias ccc -> 222
          EOS

          assert_invalid_bur(
            script: @script,
            errors: ["Invalid line: create alias bbb > 111"],
          )
        end
      end

      context "a script that searches a pool after an earlier line changes it" do
        should "fail" do
          pool = create(:pool, name: "cute_pool")

          assert_invalid_bur(
            script: "update bar -> pool:#{pool.id}\nupdate pool:cute_pool -> foo",
            errors: ["Can't use {{pool:cute_pool}} after an earlier line changes it (move this line before the change, or split it into separate requests)"],
          )
          assert_invalid_bur(
            script: "convert pool:cute_pool -> cute\nupdate pool:#{pool.id} -> foo",
            errors: ["Can't use {{pool:cute_pool}} after an earlier line changes it (move this line before the change, or split it into separate requests)"],
          )
        end
      end

      context "a script that changes the same pool in more than one line" do
        should "fail" do
          create(:pool, name: "cute_pool")

          assert_invalid_bur(
            script: "update bar -> pool:cute_pool\nupdate baz -> -pool:cute_pool",
            errors: ["Can't change {{pool:cute_pool}} in more than one line (split it into separate requests)"],
          )
        end
      end

      context "a script that searches a pool before changing it, or in more than one line" do
        should "validate" do
          pool = create(:pool, name: "cute_pool")

          assert_equal(true, build(:bulk_update_request, script: "update pool:cute_pool -> foo\nconvert pool:#{pool.id} -> cute").valid?)
          assert_equal(true, build(:bulk_update_request, script: "update pool:cute_pool -> foo\nnuke pool:cute_pool").valid?)
          assert_equal(true, build(:bulk_update_request, script: "update pool:cute_pool -> foo\nupdate pool:#{pool.id} bar -> baz").valid?)
        end

        should "process a search of a pool followed by converting it" do
          post = create(:post, tag_string: "bar")
          pool = create(:pool, name: "cute_pool", post_ids: [post.id])

          create_bur!("update pool:cute_pool -> foo\nconvert pool:#{pool.id} -> cute", @admin)

          assert_equal("bar cute foo", post.reload.tag_string)
          assert_equal(true, pool.reload.is_deleted?)
        end
      end

      context "a script with extra whitespace" do
        should "validate" do
          @script = %{
            create alias aaa -> 000

            create alias bbb -> 111
          }

          @bur = create(:bulk_update_request, script: @script)
          assert_equal(true, @bur.valid?)
        end

        should "accept full-width spaces and tabs between words" do
          create_bur!("alias\u3000aaa\u3000->\u3000bbb\nalias\tccc\t->\tddd", @admin)

          assert_equal([%w[aaa bbb], %w[ccc ddd]], TagAlias.active.pluck(:antecedent_name, :consequent_name).sort)
        end
      end

      context "a script with a # inside a tag name" do
        should "not read the # as a comment" do
          post = create(:post, tag_string: "foo_#")
          tag = create(:tag, name: "a#b", category: Tag.categories.artist)
          create_bur!("rename foo_# -> bar\ncategory a#b -> general", @admin)

          assert_equal("bar", post.reload.tag_string)
          assert_equal(true, tag.reload.general?)
        end
      end

      context "a bulk update request that is too long" do
        should "fail" do
          assert_invalid_bur(
            script: "nuke touhou\n" * 101,
            errors: ["Bulk update request is too long (maximum size: 100 lines). Split your request into smaller chunks and try again."],
          )
        end
      end

      context "a bulk update request with the maximum number of lines" do
        should "be valid" do
          assert(build(:bulk_update_request, script: (1..100).map { |n| "update foo_#{n} -> bar" }.join("\n")).valid?)
        end
      end

      context "a bulk update request with duplicate lines" do
        should "fail" do
          assert_invalid_bur(
            script: "imply a -> b\nimply a -> b\n",
            errors: ["Duplicate line found: create implication [[a]] -> [[b]]"],
          )
        end
      end
    end

    context "when the script is updated" do
      should "validate the new script" do
        bur = build(:bulk_update_request, script: "remove alias aaa -> bbb")
        assert_equal(false, bur.valid?)

        bur.script = "create alias aaa -> bbb"
        assert_equal(true, bur.valid?)

        bur.script = "remove alias ccc -> ddd"
        assert_equal(false, bur.valid?)
        assert_equal(["Can't remove alias [[ccc]] -> [[ddd]] (alias doesn't exist)"], bur.errors[:base])
      end

      should "update the BUR's list of affected tags" do
        create(:tag_alias, antecedent_name: "ccc", consequent_name: "222")
        create(:tag_implication, antecedent_name: "ddd", consequent_name: "333")
        create(:tag, name: "iii")

        @script = <<~EOS
          create alias aaa -> 000
          create implication bbb -> 111
          remove alias ccc -> 222
          remove implication ddd -> 333
          mass update eee id:1 -fff ~ggg hhh* -> 444 -555
          category iii -> meta
        EOS

        @bur = create(:bulk_update_request, script: "create alias aaa -> bbb")
        assert_equal(%w[aaa bbb], @bur.tags)

        @bur.update!(script: @script)
        assert_equal(%w[000 111 222 333 444 555 aaa bbb ccc ddd eee fff ggg iii], @bur.tags)
      end
    end

    context "on approval" do
      setup do
        @post = create(:post, tag_string: "foo aaa")
        @script = '
          create alias foo -> bar
          create implication bar -> baz
          mass update aaa -> bbb blah
        '

        @bur = create_bur!(@script, @admin)

        @ta = TagAlias.where(antecedent_name: "foo", consequent_name: "bar").first
        @ti = TagImplication.where(antecedent_name: "bar", consequent_name: "baz").first
      end

      should "set the BUR approver" do
        assert_equal(@admin.id, @bur.approver.id)
      end

      should "create aliases/implications" do
        assert_equal("active", @ta.status)
        assert_equal("active", @ti.status)
      end

      should "process mass updates" do
        assert_equal("aaa bar baz bbb blah", @post.reload.tag_string)
      end

      should "set the alias/implication approvers" do
        assert_equal(@admin.id, @ta.approver.id)
        assert_equal(@admin.id, @ti.approver.id)
      end

      should "set the BUR as approved" do
        assert_equal("approved", @bur.reload.status)
      end

      should "update the post as DanbooruBot" do
        assert_equal(User.system, @post.versions.last.updater)
      end

      should "set the BUR as failed if there is an unexpected error during processing" do
        @bur = create(:bulk_update_request, script: "alias one -> two")
        TagAlias.any_instance.stubs(:process!).raises(RuntimeError.new("oh no"))

        assert_equal("pending", @bur.status)
        @bur.approve!(@admin)
        assert_equal("processing", @bur.status)

        assert_raises(RuntimeError) { perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob) }
        assert_equal("failed", @bur.reload.status)

        assert_equal("active", TagAlias.find_by!(antecedent_name: "one", consequent_name: "two").status)
        assert_equal("alias one -> two", @bur.script)
        assert_equal(@admin, @bur.approver)
      end

      should "only change the posts with the tag when the tag is an emoticon" do
        as(@admin) { create(:wiki_page, title: ";)") }
        as(@admin) { create(:wiki_page, title: "one_eye_closed") }
        sad_post = create(:post, tag_string: "1girl :(")
        wink_post = create(:post, tag_string: "1girl ;)")
        other_post = create(:post, tag_string: "1girl")

        create_bur!("imply ;) -> one_eye_closed", @admin)
        assert_equal("1girl ;) one_eye_closed", wink_post.reload.tag_string)

        create_bur!("mass update :( -> frown", @admin)
        assert_equal("1girl :( frown", sad_post.reload.tag_string)

        create_bur!("alias :( -> sad_face", @admin)
        assert_equal("1girl frown sad_face", sad_post.reload.tag_string)

        create_bur!("nuke ;)", @admin)
        assert_equal("1girl one_eye_closed", wink_post.reload.tag_string)
        assert_equal("1girl", other_post.reload.tag_string)
      end
    end

    context "when a bulk update request fails" do
      should "allow it to be approved again" do
        @post = create(:post, tag_string: "foo aaa")
        @bur = create(:bulk_update_request, script: "alias foo -> bar")

        TagAlias.any_instance.stubs(:process!).raises(RuntimeError.new("oh no"))
        @bur.approve!(@admin)
        assert_raises(RuntimeError) { perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob) }

        assert_equal("aaa foo", @post.reload.tag_string)

        assert_equal("failed", @bur.reload.status)
        assert_not_nil(@bur.forum_topic)
        assert_equal(@admin, @bur.approver)

        @ta = TagAlias.find_by!(antecedent_name: "foo", consequent_name: "bar")
        assert_equal("active", @ta.status)
        assert_equal(@admin, @ta.approver)
        assert_equal(@bur.forum_topic, @ta.forum_topic)

        TagAlias.any_instance.unstub(:process!)
        @bur.approve!(@admin)
        perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob)

        assert_equal("aaa bar", @post.reload.tag_string)

        assert_equal("approved", @bur.reload.status)
        assert_not_nil(@bur.forum_topic)
        assert_equal(@admin, @bur.approver)

        assert_equal("active", @ta.reload.status)
        assert_equal(@admin, @ta.approver)
        assert_equal(@bur.forum_topic, @ta.forum_topic)
      end

      should "allow it to be approved again after an earlier line created an implication" do
        bur = create(:bulk_update_request, script: "imply aaa -> bbb\nalias foo -> bar")

        TagAlias.any_instance.stubs(:process!).raises(RuntimeError.new("oh no"))
        bur.approve!(@admin)
        assert_raises(RuntimeError) { perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob) }
        assert_equal("failed", bur.reload.status)

        TagAlias.any_instance.unstub(:process!)
        bur.approve!(@admin)
        perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob)

        assert_equal("approved", bur.reload.status)
        assert_equal(1, TagImplication.active.where(antecedent_name: "aaa", consequent_name: "bbb").count)
        assert_equal(true, TagAlias.active.exists?(antecedent_name: "foo", consequent_name: "bar"))
      end
    end

    should "create a forum topic" do
      user = create(:user)
      bur = create(:bulk_update_request, user: user, reason: "zzz", script: "create alias aaa -> bbb")

      assert_equal(true, bur.forum_post.present?)
      assert_match(/\[bur:#{bur.id}\]/, bur.forum_post.body)
      assert_match(/zzz/, bur.forum_post.body)
      assert_equal(user, bur.forum_topic.creator)
      assert_equal(user, bur.forum_topic.updater)
      assert_equal(user, bur.forum_post.creator)
      assert_equal(user, bur.forum_post.updater)
    end

    context "with an associated forum topic" do
      setup do
        @topic = create(:forum_topic, title: "[bulk] hoge", creator: @admin)
        @post = create(:forum_post, topic: @topic, creator: @admin)
        @req = create(:bulk_update_request, script: "create alias AAA -> BBB", forum_topic: @topic, forum_post: @post)
      end

      should "leave the BUR pending if there is a validation error during approval" do
        @req.stubs(:update!).raises(BulkUpdateRequest::Processor::Error.new("blah"))
        assert_equal("pending", @req.reload.status)
      end

      should "leave the BUR pending if there is an unexpected error during approval" do
        @req.forum_updater.stubs(:update).raises(RuntimeError.new("blah"))
        assert_raises(RuntimeError) { @req.approve!(@admin) }

        # XXX Raises "Couldn't find BulkUpdateRequest without an ID". Possible
        # rails bug? (cf rails #34637, #34504, #30167, #15018).
        # @req.reload

        @req = BulkUpdateRequest.find(@req.id)
        assert_equal("pending", @req.status)
      end

      should "create a forum post on approval" do
        @req.approve!(@admin)

        assert_equal("processing", @req.status)
        assert_equal(%{The "bulk update request ##{@req.id}":/bulk_update_requests?search%5Bid%5D=#{@req.id} (forum ##{@post.id}) has been approved by @#{@admin.name}.}, @topic.forum_posts.last.body)
        assert_equal(User.system, @topic.forum_posts.last.creator)
        assert_equal(User.system, @topic.forum_posts.last.updater)
      end

      should "not send @mention dmails to the approver" do
        assert_no_difference("Dmail.count") do
          @req.approve!(@admin)
        end
      end
    end

    context "that doesn't belong to a forum post" do
      setup do
        @bur = create(:bulk_update_request)
        @bur.update!(forum_post: nil)
      end

      should "not fail to be rejected" do
        @bur.reject!

        assert_equal("rejected", @bur.status)
      end

      should "not fail to be approved" do
        assert_can_approve_bur(@bur, @admin)
      end
    end

    context "in a deleted forum topic" do
      should "create a deleted forum post on rejection" do
        bur = create(:bulk_update_request)
        bur.forum_topic.update!(is_deleted: true, updater: create(:moderator_user))

        assert_difference("ForumPost.count", 1) { bur.reject! }
        assert_equal(true, bur.forum_topic.forum_posts.last.is_deleted?)
      end
    end

    context "with a reason that the forum post can't be created with" do
      setup do
        @user = create(:user)
        @reason = 11.times.map { |i| "@user_#{i}" }.join(" ")
      end

      should "not create the BUR, topic, or post in a new topic" do
        bur = build(:bulk_update_request, user: @user, reason: @reason)

        assert_no_difference(["BulkUpdateRequest.count", "ForumTopic.count", "ForumPost.count"]) do
          assert_equal(false, as(@user) { bur.save })
        end

        assert_equal(["Reason can't mention more than 10 users"], bur.errors.full_messages)
      end

      should "not create the BUR or post in an existing topic" do
        topic = create(:forum_topic)
        bur = build(:bulk_update_request, user: @user, forum_topic: topic, reason: @reason)

        assert_no_difference(["BulkUpdateRequest.count", "ForumPost.count"]) do
          assert_equal(false, as(@user) { bur.save })
        end

        assert_equal(["Reason can't mention more than 10 users"], bur.errors.full_messages)
      end
    end

    context "when searching" do
      setup do
        @bur1 = create(:bulk_update_request, title: "foo", script: "create alias aaa -> bbb", user: @admin, approver: @admin, status: "approved")
        @bur2 = create(:bulk_update_request, title: "bar", script: "create implication bbb -> ccc", user: @admin)
      end

      should "search by creator, approver, and status" do
        assert_search_equals(@bur1, user_name: @admin.name, approver_name: @admin.name, status: "approved")
      end

      context "by score" do
        setup do
          @user1 = create(:user)
          @user2 = create(:user)
          @user3 = create(:user)
          create(:forum_post_vote, forum_post: @bur1.forum_post, creator: @user1, score: 1)
          create(:forum_post_vote, forum_post: @bur1.forum_post, creator: @user2, score: 1)
          create(:forum_post_vote, forum_post: @bur2.forum_post, creator: @user3, score: -1)
        end

        should "filter by exact score" do
          assert_search_equals(@bur1, score: "2")
          assert_search_equals(@bur2, score: "-1")
        end

        should "filter by score greater than" do
          assert_search_equals(@bur1, score: ">0")
        end

        should "filter by score less than" do
          assert_search_equals(@bur2, score: "<0")
        end

        should "order by score descending" do
          assert_search_equals([@bur1, @bur2], order: "score_desc")
        end

        should "order by score ascending" do
          assert_search_equals([@bur2, @bur1], order: "score_asc")
        end

        should "search and order by score" do
          assert_search_equals([@bur2, @bur1], order: "score_asc", score: ">-20")
        end
      end

      context "by can_approve" do
        setup do
          @artist_tag = create(:artist_tag, name: "some_artist", post_count: 10)
          @character_tag1 = create(:character_tag, name: "some_character", post_count: 50)
          @character_tag2 = create(:character_tag, name: "another_character", post_count: 100)
          @small_tag = create(:tag, name: "small_tag", post_count: 200)
          @large_tag = create(:tag, name: "large_tag", post_count: 201)
          create(:wiki_page, title: @character_tag1.name)
          create(:wiki_page, title: @character_tag2.name)

          @builder = create(:builder_user)
          @mod = create(:mod_user)

          @bur3 = create(:bulk_update_request, script: "create alias #{@artist_tag.name} -> some_other_artist")

          @bur4 = create(:bulk_update_request, script: "create implication #{@character_tag1.name} -> #{@character_tag2.name}")

          @bur5 = create(:bulk_update_request, script: "category #{@small_tag.name} -> character")

          @bur6 = create(:bulk_update_request, script: "category #{@large_tag.name} -> character")
        end

        should "find BURs the user can approve" do
          assert_search_equals(@bur3, can_approve: "true", current_user: @builder)
          assert_search_equals([@bur2, @bur3, @bur4, @bur5], can_approve: "true", current_user: @mod, order: "id_asc")
          assert_search_equals([@bur2, @bur3, @bur4, @bur5, @bur6], can_approve: "true", current_user: @admin, order: "id_asc")
        end

        should "find BURs the user can't approve" do
          assert_search_equals([@bur2, @bur4, @bur5, @bur6], can_approve: "false", current_user: @builder, order: "id_asc")
          assert_search_equals(@bur6, can_approve: "false", current_user: @mod)
          assert_search_equals([], can_approve: "false", current_user: @admin)
        end

        should "exclude BURs that aren't pending" do
          assert_not_includes(BulkUpdateRequest.search({ can_approve: "true" }, @admin).ids, @bur1.id)
          assert_not_includes(BulkUpdateRequest.search({ can_approve: "false" }, @admin).ids, @bur1.id)
        end

        should "only check what a small -> big alias moves when approving, not when showing the Approve button" do
          create(:tag, name: "#{@character_tag1.name}_(cosplay)", post_count: 1000)
          create(:character_tag, name: "large_character", post_count: 1000)
          bur = create(:bulk_update_request, script: "alias #{@character_tag1.name} -> large_character")

          assert_equal(true, Pundit.policy!(@mod, bur).approve?)

          assert_cannot_approve_bur(bur, @mod, "Can't approve create alias [[#{@character_tag1.name}]] -> [[large_character]] ([[#{@character_tag1.name}_(cosplay)]] is too large; requires Admin)")
        end
      end
    end
  end
end
