require "test_helper"

class PostTest < ActiveSupport::TestCase
  def self.assert_invalid_tag(tag_name)
    should "not allow '#{tag_name}' to be tagged" do
      post = create(:post, tag_string: "touhou #{tag_name}")

      assert_equal("touhou", post.tag_string)
      assert_equal(1, post.warnings[:base].grep(/Couldn't add tag/).count)
    end
  end

  setup do
    travel_to(2.weeks.ago) do
      @user = create(:user)
    end
    CurrentUser.user = @user
  end

  def teardown
    CurrentUser.user = nil
  end

  context "Deletion:" do
    context "Expunging a post" do
      setup do
        @post = create(:post_with_file, tag_string: "1girl solo", uploader: @user, filename: "jpg/test.jpg")
        Favorite.create!(post: @post, user: @user)
        create(:favorite_group, post_ids: [@post.id])
        perform_enqueued_jobs # perform IqdbAddPostJob
      end

      should "expunge a post via background job" do
        assert_enqueued_with(job: ExpungePostJob, args: [{ post: @post, user: @user }]) do
          @post.expunge_later!(@user)
        end

        assert_equal(true, Post.exists?(@post.id))

        perform_enqueued_jobs
        assert_equal(false, Post.exists?(@post.id))
      end

      should "log a modaction" do
        @post.expunge!(@user)

        assert_equal(1, ModAction.count)
        assert_equal("post_permanent_delete", ModAction.last.category)
        assert_equal(@user, ModAction.last.creator)
        assert_nil(ModAction.last.subject)
      end

      should "delete the files" do
        assert_nothing_raised { @post.file(:"180x180") }
        assert_nothing_raised { @post.file(:original) }

        @post.expunge!

        assert_raise(StandardError) { @post.file(:"180x180") }
        assert_raise(StandardError) { @post.file(:original) }
      end

      should "mark the media asset as deleted" do
        @post.expunge!

        assert_equal("deleted", @post.media_asset.status)
      end

      should "remove all favorites" do
        @post.expunge!

        assert_equal(0, @post.favorites.count)
        assert_equal(0, @user.favorites.count)
        assert_equal(0, @user.reload.favorite_count)
      end

      should "remove all favgroups" do
        assert_equal(1, FavoriteGroup.for_post(@post.id).count)
        @post.expunge!
        assert_equal(0, FavoriteGroup.for_post(@post.id).count)
      end

      should "destroy all modactions belonging to the post" do
        create(:mod_action, description: "deleted post ##{@post.id}", category: :post_delete, subject: @post)
        create(:mod_action, description: "undeleted post ##{@post.id}", category: :post_undelete, subject: @post)
        create(:mod_action, description: "banned post ##{@post.id}", category: :post_ban, subject: @post)
        create(:mod_action, description: "unbanned post ##{@post.id}", category: :post_unban, subject: @post)

        @post.expunge!(@user)

        assert_equal(1, ModAction.count)
        assert_equal("post_permanent_delete", ModAction.last.category)
        assert_equal(@user, ModAction.last.creator)
        assert_nil(ModAction.last.subject)
      end

      should "decrement the tag post counts" do
        assert_equal(1, Tag.find_by_name("1girl").post_count)
        assert_equal(1, Tag.find_by_name("solo").post_count)

        @post.expunge!

        assert_equal(0, Tag.find_by_name("1girl").post_count)
        assert_equal(0, Tag.find_by_name("solo").post_count)
      end

      should "decrement the uploader's upload count" do
        assert_difference("@post.uploader.reload.post_upload_count", -1) do
          @post.expunge!
        end
      end

      should "decrement the user's note update count" do
        create(:note, post: @post)
        assert_difference(["@post.uploader.reload.note_update_count"], -1) do
          @post.expunge!
        end
      end

      should "decrement the user's post update count" do
        assert_difference(["@post.uploader.reload.post_update_count"], -1) do
          @post.expunge!
        end
      end

      should "decrement the user's favorite count" do
        assert_difference(["@post.uploader.reload.favorite_count"], -1) do
          @post.expunge!
        end
      end

      should "remove the post from iqdb" do
        Danbooru.config.stubs(:iqdb_url).returns("http://localhost:5588")
        stub_request(:delete, "http://localhost:5588/images/#{@post.id}").to_return_json(body: {})

        @post.expunge!
        perform_enqueued_jobs

        assert_requested(:delete, "http://localhost:5588/images/#{@post.id}")
      end

      context "that belongs to a pool" do
        setup do
          SqsService.any_instance.stubs(:send_message)
          @pool = create(:pool)
          @pool.add!(@post)

          @deleted_pool = create(:pool, post_ids: [@post.id], is_deleted: true)

          @post.expunge!
        end

        should "remove the post from all pools" do
          assert_equal([], @pool.reload.post_ids)
        end

        should "remove the post from deleted pools" do
          assert_equal([], @deleted_pool.reload.post_ids)
        end

        should "destroy the record" do
          assert_equal([], @post.errors.full_messages)
          assert_equal(false, Post.exists?(id: @post.id))
        end
      end
    end

    context "Deleting a post" do
      context "that is pending" do
        setup do
          @post = create(:pending_post)
        end

        should "delete the post and add a flag with the reason" do
          @post.delete!("test")

          assert_equal(true, @post.is_deleted)
          assert_equal(1, @post.flags.size)
          assert_match(/test/, @post.flags.last.reason)
        end
      end

      context "that is still in cooldown after being flagged" do
        should "delete the post and add a second flag" do
          flag = create(:post_flag)
          flag.post.delete!("test deletion")

          assert_equal(true, flag.post.is_deleted)
          assert_equal(2, flag.post.flags.size)
        end
      end

      should "toggle the is_deleted flag" do
        post = create(:post)
        assert_equal(false, post.is_deleted?)
        post.delete!("test")
        assert_equal(true, post.is_deleted?)
      end
    end
  end

  context "Parenting:" do
    context "Assigning a parent to a post" do
      should "not allow parent IDs that don't exist" do
        post = create(:post)
        post.update(parent_id: 999_999_999)

        assert_equal(["post does not exist"], post.errors[:parent])
      end

      should "not allow parent: values that aren't post IDs" do
        parent = create(:post)
        other = create(:post)
        post = create(:post, parent: parent, tag_string: "aaa")

        post.update(tag_string: "bbb parent:#{other.id}abc")
        assert_equal(["Could not update parent (parent:#{other.id}abc is not a valid post ID)"], post.errors[:base])

        post.update(tag_string: "bbb parent:abc -parent:def")
        assert_equal(["Could not update parent (parent:abc is not a valid post ID)", "Could not update parent (-parent:def is not a valid post ID)"], post.errors[:base])

        assert_equal(parent.id, post.reload.parent_id)
        assert_equal("aaa", post.tag_string)
      end

      should "ignore an empty parent: metatag" do
        parent = create(:post)
        post = create(:post, parent: parent, tag_string: "aaa")

        assert_equal(true, post.update(tag_string: "bbb parent:"))
        assert_equal("bbb", post.reload.tag_string)
        assert_equal(parent.id, post.parent_id)
      end

      should "not allow a post to be its own parent" do
        post = create(:post)
        post.update(parent_id: post.id)

        assert_equal(["Post cannot have itself as a parent"], post.errors[:base])
      end

      should "not allow a post to be its own great-grandparent" do
        p1 = create(:post)
        p2 = create(:post)
        p3 = create(:post)

        p1.update(parent: p2)
        p2.update(parent: p3)
        p3.update(parent: p1)

        assert_equal(["Post cannot have itself as a parent"], p3.errors[:base])
      end

      should "not raise a stack error when editing a post whose parent-child relationship already forms a cycle" do
        p1 = create(:post)
        p2 = create(:post)

        # Simulate a race condition where two posts end up with each other as parent (see issue #6324).
        p1.update_column(:parent_id, p2.id) # rubocop:disable Rails/SkipsModelValidations
        p2.update_column(:parent_id, p1.id) # rubocop:disable Rails/SkipsModelValidations

        assert_nothing_raised do
          p1.update(parent_id: nil)
        end

        assert_equal(true, p1.valid?)
        assert_nil(p1.reload.parent_id)
        assert_equal(p1.id, p2.reload.parent_id)
      end

      should "keep a parent changed by someone else when the parent wasn't changed in the form" do
        old_parent = create(:post)
        new_parent = create(:post)
        post = create(:post, parent: old_parent)
        post.update!(parent: new_parent)

        post = Post.find(post.id)
        post.update(parent_id: old_parent.id.to_s, old_parent_id: old_parent.id.to_s)

        assert_equal(new_parent.id, post.reload.parent_id)
      end

      should "keep a source changed by someone else when the source wasn't changed in the form" do
        post = Post.find(create(:post, source: "https://example.com/new").id)
        post.update(source: "https://example.com/old", old_source: "https://example.com/old")

        assert_equal("https://example.com/new", post.reload.source)
      end

      should "not allow setting a parent whose ancestors form a loop" do
        p1 = create(:post)
        p2 = create(:post)
        p3 = create(:post)

        p1.update_column(:parent_id, p2.id) # rubocop:disable Rails/SkipsModelValidations
        p2.update_column(:parent_id, p1.id) # rubocop:disable Rails/SkipsModelValidations
        p3.update(parent: p1)

        assert_equal(["Post cannot have a parent-child chain more than 4 levels deep"], p3.errors[:base])
        assert_nil(p3.reload.parent_id)
      end

      should "not load more than 4 ancestors" do
        posts = create_list(:post, 6)
        posts.each_cons(2) { |child, parent| child.update_column(:parent_id, parent.id) } # rubocop:disable Rails/SkipsModelValidations

        assert_equal(posts[1..4], posts.first.reload.ancestors)
      end

      should "not allow swapping with a child post the user can't edit" do
        parent = create(:post)
        child = create(:post, parent: parent, is_banned: true)

        as(create(:member_user)) do
          parent.update(parent: child)
        end

        assert_equal(["Could not set post ##{child.id} as parent (you don't have permission to edit post ##{child.id})"], parent.errors[:base])
        assert_nil(parent.reload.parent_id)
        assert_equal(parent.id, child.reload.parent_id)
      end

      should "not allow breaking an existing parent loop with a post the user can't edit" do
        p1 = create(:post)
        p2 = create(:post, parent: p1, is_banned: true)

        # Simulate a race condition where two posts end up with each other as parent (see issue #6324).
        p1.update_column(:parent_id, p2.id) # rubocop:disable Rails/SkipsModelValidations

        as(create(:member_user)) do
          assert_equal(false, Post.find(p1.id).update(parent_id: p2.id))
        end

        assert_equal(p1.id, p2.reload.parent_id)
      end

      should "not count the new parent as a child when swapping posts in a 4 level deep chain" do
        p1 = create(:post)
        p2 = create(:post, parent: p1)
        p3 = create(:post, parent: p2)
        create(:post, parent: p3)

        assert_equal(true, Post.find(p1.id).update(parent: p2))
        assert_equal(p2.id, p1.reload.parent_id)
        assert_nil(p2.reload.parent_id)
      end

      should "not allow parent-child relationships more than 4 levels deep" do
        p1 = create(:post, parent: nil)
        p2 = create(:post, parent: p1)
        p3 = create(:post, parent: nil)
        p4 = create(:post, parent: p3)
        p5 = create(:post, parent: p4)

        p3.update(parent: p2)

        assert_equal(["Post cannot have a parent-child chain more than 4 levels deep"], p3.errors[:base])
      end

      should "not allow a post to have too many children" do
        p1 = create(:post)
        p2 = create(:post)
        create_list(:post, Post::MAX_CHILD_POSTS, parent: p1)

        p2.update(parent: p1)

        assert_equal(["post ##{p1.id} cannot have more than 30 child posts"], p2.errors[:base])
      end

      should "update the has_children flag on the parent" do
        p1 = create(:post)
        assert_equal(false, p1.has_children?)

        create(:post, parent: p1)
        assert_equal(true, p1.reload.has_children?)
      end

      should "update the has_children flag on the old parent" do
        p1 = create(:post)
        p2 = create(:post)
        c1 = create(:post, parent: p1)
        c1.parent_id = p2.id
        c1.save
        p1.reload
        p2.reload
        assert_equal(false, p1.has_children?)
        assert_equal(true, p2.has_children?)
      end

      should "update the has_children flag on a parent that fails validation" do
        parent = create(:post)
        parent.update_column(:source, "x" * 1201) # rubocop:disable Rails/SkipsModelValidations
        create(:post, parent: parent)

        assert_equal(true, parent.reload.has_children?)
        assert_equal(true, parent.has_active_children?)
      end

      should "swap the parent and child when setting the parent to the child" do
        parent = create(:post)
        child = create(:post, parent: parent)
        parent.update!(parent: child)

        assert_equal(child.reload.id, parent.reload.parent_id)
        assert_nil(child.parent_id)
        assert_equal(false, parent.has_children?)
        assert_equal(true, child.has_children?)
      end
    end

    context "Expunging a post with" do
      context "a parent" do
        should "reset the has_children flag of the parent" do
          p1 = create(:post)
          c1 = create(:post_with_file, parent_id: p1.id)
          c1.expunge!
          p1.reload
          assert_equal(false, p1.has_children?)
        end

        should "keep the has_children flag of the parent if it has other children" do
          p1 = create(:post)
          c1 = create(:post_with_file, parent_id: p1.id)
          create(:post, parent_id: p1.id)
          c1.expunge!
          p1.reload
          assert_equal(true, p1.has_children?)
        end
      end

      context "one child" do
        should "clear the parent of children that fail validation" do
          p1 = create(:post_with_file)
          c1 = create(:post, parent: p1)
          c1.update_column(:source, "x" * 1201) # rubocop:disable Rails/SkipsModelValidations
          p1.expunge!

          assert_nil(c1.reload.parent_id)
          assert_nil(c1.versions.last.parent_id)
        end

        should "remove the parent of that child" do
          p1 = create(:post_with_file)
          c1 = create(:post, parent_id: p1.id)
          p1.expunge!
          c1.reload
          assert_nil(c1.parent)
        end
      end

      context "two or more children" do
        setup do
          # ensure initial post versions won't be merged.
          travel_to(1.day.ago) do
            @p1 = create(:post_with_file)
            @c1 = create(:post, parent_id: @p1.id)
            @c2 = create(:post, parent_id: @p1.id)
            @c3 = create(:post, parent_id: @p1.id)
          end
        end

        should "save a post version record for each child" do
          assert_difference(["@c1.versions.count", "@c2.versions.count", "@c3.versions.count"]) do
            @p1.expunge!
            @c1.reload
            @c2.reload
            @c3.reload
          end
        end
      end
    end

    context "Deleting a post with" do
      context "a parent" do
        should "not reassign favorites to the parent by default" do
          p1 = create(:post)
          c1 = create(:post, parent: p1)
          user = create(:gold_user)
          create(:favorite, post: c1, user: user)
          c1.delete!("test")
          p1.reload
          assert_equal(true, Favorite.exists?(post: c1, user: user))
          assert_equal(false, Favorite.exists?(post: p1, user: user))
        end

        should "reassign favorites to the parent if specified" do
          p1 = create(:post)
          c1 = create(:post, parent: p1)
          user = create(:gold_user)
          create(:favorite, post: c1, user: user)
          c1.delete!("test", move_favorites: true)
          p1.reload
          assert_equal(false, Favorite.exists?(post: c1, user: user))
          assert_equal(true, Favorite.exists?(post: p1, user: user))
        end

        should "not update the parent's has_children flag" do
          p1 = create(:post)
          c1 = create(:post, parent: p1)
          c1.delete!("test")
          p1.reload
          assert(p1.has_children?, "Parent should have children")
        end

        should "clear the has_active_children flag when the 'move favorites' option is set" do
          user = create(:gold_user)
          p1 = create(:post)
          c1 = create(:post, parent: p1)
          create(:favorite, post: c1, user: user)

          assert_equal(true, p1.reload.has_active_children?)
          c1.delete!("test", move_favorites: true)
          assert_equal(false, p1.reload.has_active_children?)
        end
      end

      context "one child" do
        should "not remove the has_children flag" do
          p1 = create(:post)
          create(:post, parent: p1)

          p1.delete!("test")
          assert_equal(true, p1.reload.has_children?)
        end

        should "not remove the parent of that child" do
          p1 = create(:post)
          c1 = create(:post, parent: p1)

          p1.delete!("test")
          assert_not_nil(c1.reload.parent)
        end
      end

      context "two or more children" do
        should "not reparent all children to the first child" do
          p1 = create(:post)
          c1 = create(:post, parent: p1)
          c2 = create(:post, parent: p1)
          c3 = create(:post, parent: p1)

          p1.delete!("test")
          assert_equal(p1, c1.reload.parent)
          assert_equal(p1, c2.reload.parent)
          assert_equal(p1, c3.reload.parent)
        end
      end
    end
  end

  context "Moderation:" do
    context "A deleted post" do
      should "be appealed" do
        @post = create(:deleted_post)
        create(:post_appeal, post: @post)

        assert(@post.is_deleted?)
        assert_equal(1, @post.appeals.count)
      end
    end

    context "Banning a post" do
      should "not log a second ban when another copy of the post was already banned" do
        post = create(:post)
        stale_post = Post.find(post.id)
        moderator = create(:moderator_user)

        assert_difference("ModAction.post_ban.count", 1) do
          post.ban!(moderator)
          stale_post.ban!(moderator)
        end

        assert_equal(true, post.reload.is_banned?)
      end

      should "not log a second unban when another copy of the post was already unbanned" do
        post = create(:post, is_banned: true)
        stale_post = Post.find(post.id)
        moderator = create(:moderator_user)

        assert_difference("ModAction.post_unban.count", 1) do
          post.unban!(moderator)
          stale_post.unban!(moderator)
        end

        assert_equal(false, post.reload.is_banned?)
      end

      should "make every image the post has had private until the post is unbanned" do
        first_replacement = create(:post_replacement)
        post = first_replacement.post.reload
        second_replacement = create(:post_replacement, post: post)
        assets = [first_replacement.old_media_asset, second_replacement.old_media_asset, second_replacement.media_asset]
        moderator = create(:moderator_user)

        post.reload.ban!(moderator)
        assert_equal([false, false, false], assets.map { |asset| asset.reload.is_public? })

        post.unban!(moderator)
        assert_equal([true, true, true], assets.map { |asset| asset.reload.is_public? })
      end

      should "keep a replaced image public if it was uploaded again as a post that isn't banned" do
        replacement = create(:post_replacement)
        old_asset = replacement.old_media_asset
        create(:post, md5: old_asset.md5, media_asset: old_asset)

        replacement.post.ban!(create(:moderator_user))

        assert_equal(true, old_asset.reload.is_public?)
        assert_equal(false, replacement.media_asset.reload.is_public?)
      end

      should "keep a replaced image private if another banned post had the same image" do
        replacement = create(:post_replacement)
        old_asset = replacement.old_media_asset
        other_replacement = create(:post_replacement)
        other_replacement.update!(old_media_asset: old_asset)
        moderator = create(:moderator_user)

        replacement.post.ban!(moderator)
        other_replacement.post.ban!(moderator)
        replacement.post.unban!(moderator)

        assert_equal(false, old_asset.reload.is_public?)
      end

      should "keep replaced images private after the post is expunged" do
        replacement = create(:post_replacement)
        post = replacement.post.reload
        post.ban!(create(:moderator_user))

        MediaAsset::Variant.any_instance.stubs(:trash_file!)
        post.expunge!(create(:admin_user))

        assert_equal(false, replacement.old_media_asset.reload.is_public?)
      end

      should "make the image of a new post by a banned artist private" do
        create(:artist, name: "banned_artist", is_banned: true)
        post = create(:post, tag_string: "banned_artist")

        assert_equal(true, post.is_banned?)
        assert_equal(false, post.media_asset.reload.is_public?)
      end

      should "make the new image private when a banned post is replaced" do
        post = create(:post)
        post.ban!(create(:moderator_user))
        replacement = create(:post_replacement, post: post)

        assert_equal(false, replacement.media_asset.reload.is_public?)
      end
    end

    context "The status of a post" do
      should "be active for a new post" do
        assert_equal("active", create(:post).reload.status)
      end

      should "be pending for a new post with the status:pending metatag" do
        assert_equal("pending", create(:post, tag_string: "tagme status:pending").reload.status)
      end

      should "be active after a pending post is approved" do
        post = create(:pending_post)
        create(:post_approval, post: post)

        assert_equal("active", post.reload.status)
      end

      should "be flagged after the post is flagged" do
        post = create(:post)
        create(:post_flag, post: post)

        assert_equal("flagged", post.reload.status)
      end

      should "be active after a flagged post is approved" do
        post = create(:post)
        create(:post_flag, post: post)
        create(:post_approval, post: post)

        assert_equal("active", post.reload.status)
      end

      should "be deleted after the post is deleted" do
        post = create(:post)
        create(:post_flag, post: post)
        post.delete!("test", user: create(:moderator_user))

        assert_equal("deleted", post.reload.status)
      end

      should "be appealed after a deleted post is appealed" do
        post = create(:deleted_post)
        create(:post_appeal, post: post)

        assert_equal("appealed", post.reload.status)
      end

      should "stay appealed when an appealed post is edited" do
        post = create(:deleted_post)
        create(:post_appeal, post: post)
        post.reload.update!(tag_string: "new_tag")

        assert_equal("appealed", post.reload.status)
      end

      should "not be changed by saving an outdated copy of the post" do
        post = create(:deleted_post)
        create(:post_appeal, post: post)
        outdated_post = Post.find(post.id)
        create(:post_approval, post: post)
        outdated_post.update!(source: "https://example.com/image.jpg")

        assert_equal("active", post.reload.status)
      end

      should "be active after an appealed post is undeleted" do
        post = create(:deleted_post)
        create(:post_appeal, post: post)
        create(:post_approval, post: post)

        assert_equal("active", post.reload.status)
      end

      should "be deleted after an appealed post is deleted again" do
        post = create(:deleted_post)
        create(:post_appeal, post: post)
        post.reload.delete!("test", user: User.system)

        assert_equal("deleted", post.reload.status)
      end

      should "be deleted after an expired appeal is pruned" do
        post = create(:deleted_post)
        create(:post_appeal, post: post, created_at: 5.days.ago)
        PostPruner.prune!

        assert_equal("deleted", post.reload.status)
      end
    end
  end

  context "Tagging:" do
    context "A post" do
      setup do
        @post = create(:post)
      end

      context "with a new tag" do
        should "create the new tag" do
          tag1 = create(:tag, name: "foo", post_count: 100, category: Tag.categories.character)
          post = create(:post, tag_string: "foo bar")
          tag2 = Tag.find_by_name("bar")

          assert_equal(1, post.tag_count_general)
          assert_equal(1, post.tag_count_character)

          assert_equal(101, tag1.reload.post_count)
          assert_equal(Tag.categories.character, tag1.category)
          assert_equal(0, tag1.versions.count)

          assert_equal(1, tag2.post_count)
          assert_equal(Tag.categories.general, tag2.category)
          assert_equal(0, tag2.versions.count)
        end
      end

      context "with a banned artist" do
        should "ban the post" do
          artist = create(:artist, is_banned: true)
          post = create(:post, tag_string: artist.name)

          assert_equal(true, post.is_banned?)
        end
      end

      context "with an artist tag that is then changed to copyright" do
        setup do
          CurrentUser.user = create(:builder_user)
          @post = Post.find(@post.id)
          @post.update(tag_string: "art:abc")
          @post = Post.find(@post.id)
          @post.update(tag_string: "copy:abc")
          @post.reload
        end

        should "update the category of the tag" do
          assert_equal(Tag.categories.copyright, Tag.find_by_name("abc").category)
        end

        should "1234 update the category cache of the tag" do
          assert_equal(Tag.categories.copyright, Cache.read("tag-category:#{Cache.hash("abc")}"))
        end

        should "update the tag counts of the posts" do
          assert_equal(0, @post.tag_count_artist)
          assert_equal(1, @post.tag_count_copyright)
          assert_equal(0, @post.tag_count_general)
        end
      end

      context "using the co: and ch: tag prefixes" do
        should "add the tags with the right category" do
          @post.update!(tag_string: "co:abc ch:xyz")

          assert_equal("abc xyz", @post.reload.tag_string)
          assert_equal(Tag.categories.copyright, Tag.find_by_name("abc").category)
          assert_equal(Tag.categories.character, Tag.find_by_name("xyz").category)
        end
      end

      context "using a tag prefix on an aliased tag" do
        setup do
          create(:tag_alias, antecedent_name: "abc", consequent_name: "xyz")
          @post = Post.find(@post.id)
          @post.update(tag_string: "art:abc")
          @post.reload
        end

        should "convert the tag to its normalized version" do
          assert_equal("xyz", @post.tag_string)
        end
      end

      context "tagged with a valid tag" do
        subject { @post }

        setup do
          create(:tag, name: "hakurei_reimu")
        end

        should allow_value("touhou 100%").for(:tag_string)
        should allow_value("touhou FOO").for(:tag_string)
        should allow_value("touhou -foo").for(:tag_string)
        should allow_value("touhou pool:foo").for(:tag_string)
        should allow_value("touhou -pool:foo").for(:tag_string)
        should allow_value("touhou newpool:foo").for(:tag_string)
        should allow_value("touhou newfavgroup:foo").for(:tag_string)
        should allow_value("touhou fav:self").for(:tag_string)
        should allow_value("touhou -fav:self").for(:tag_string)
        should allow_value("touhou upvote:self").for(:tag_string)
        should allow_value("touhou downvote:self").for(:tag_string)
        should allow_value("touhou -upvote:self").for(:tag_string)
        should allow_value("touhou -downvote:self").for(:tag_string)
        should allow_value("touhou parent:1").for(:tag_string)
        should allow_value("touhou child:1").for(:tag_string)
        should allow_value("touhou source:foo").for(:tag_string)
        should allow_value("touhou rating:z").for(:tag_string)

        # \u3000 = ideographic space, \u00A0 = no-break space
        should allow_value("touhou\u3000foo").for(:tag_string)
        should allow_value("touhou\u00A0foo").for(:tag_string)

        should allow_value("/hr").for(:tag_string)
      end

      context "tagged with an invalid tag" do
        context "that doesn't already exist" do
          assert_invalid_tag("user:evazion")
          assert_invalid_tag("*~foo")
          assert_invalid_tag("*-foo")
          assert_invalid_tag(",-foo")

          assert_invalid_tag("___")
          assert_invalid_tag("~foo")
          assert_invalid_tag("_foo")
          assert_invalid_tag("foo_")
          assert_invalid_tag("foo__bar")
          assert_invalid_tag("foo*bar")
          assert_invalid_tag("foo,bar")
          assert_invalid_tag("foo\abar")
          assert_invalid_tag("café")
          assert_invalid_tag("東方")
          assert_invalid_tag("gen:char:foo")
          assert_invalid_tag("general:newpool:a")
          assert_invalid_tag("general:newfavgroup:a")
          assert_invalid_tag("general:rating:g")
        end

        context "that already exists" do
          setup do
            %W[___ ~foo _foo foo_ foo__bar foo*bar foo,bar foo\abar café 東方 new search].each do |tag|
              build(:tag, name: tag).save(validate: false)
            end
          end

          assert_invalid_tag("___")
          assert_invalid_tag("~foo")
          assert_invalid_tag("_foo")
          assert_invalid_tag("foo_")
          assert_invalid_tag("foo__bar")
          assert_invalid_tag("foo*bar")
          assert_invalid_tag("foo,bar")
          assert_invalid_tag("foo\abar")
          assert_invalid_tag("café")
          assert_invalid_tag("東方")
          assert_invalid_tag("new")
          assert_invalid_tag("search")
        end
      end

      context "tagged with an abbreviation" do
        should "expand the abbreviation" do
          create(:tag, name: "hair_ribbon", post_count: 300_000)
          create(:tag, name: "hakurei_reimu", post_count: 50_000)

          @post.update!(tag_string: "aaa /hr")
          assert_equal("aaa hair_ribbon", @post.reload.tag_string)
        end
      end

      context "tagged with a tag string containing newlines" do
        should "not include the newlines in the tags" do
          @post.update!(tag_string: "bkub\r\ntouhou\r\nchen  inaba_tewi\nhonk_honk\n")

          assert_equal("bkub chen honk_honk inaba_tewi touhou", @post.tag_string)
        end
      end

      context "tagged with a deprecated tag" do
        should "not remove the tag if the tag was already in the post" do
          bad_tag = create(:tag, name: "bad_tag")
          old_post = create(:post, tag_string: "bad_tag")
          bad_tag.update!(is_deprecated: true, updater: create(:user))
          old_post.update!(tag_string: "asd bad_tag")

          assert_equal("asd bad_tag", old_post.reload.tag_string)
          assert_no_match(/The following tags are deprecated and could not be added: \[\[a_bad_tag\]\]/, @post.warnings.full_messages.join)
        end

        should "not add the tag if it is being added" do
          create(:tag, name: "a_bad_tag", is_deprecated: true)
          @post.update!(tag_string: "asd a_bad_tag")

          assert_equal("asd", @post.reload.tag_string)
          assert_match(/The following tags are deprecated and could not be added: \[\[a_bad_tag\]\]/, @post.warnings.full_messages.join)
        end

        should "not add the tag when it contains a category prefix" do
          create(:tag, name: "a_bad_tag", is_deprecated: true)
          @post.update!(tag_string: "asd char:a_bad_tag")

          assert_equal("asd", @post.reload.tag_string)
          assert_equal(0, @post.tag_count_character)
          assert_equal(1, @post.tag_count_general)
          assert_match(/The following tags are deprecated and could not be added: \[\[a_bad_tag\]\]/, @post.warnings.full_messages.join)
        end

        should "not warn about the tag being deprecated when the tag is added and removed in the same edit" do
          create(:tag, name: "a_bad_tag", is_deprecated: true)
          @post.update!(tag_string: "asd a_bad_tag -a_bad_tag")

          assert_equal("asd", @post.reload.tag_string)
          assert_no_match(/The following tags are deprecated and could not be added: \[\[a_bad_tag\]\]/, @post.warnings.full_messages.join)
        end
      end

      context "tagged with a metatag" do
        context "for a tag category prefix" do
          should "set the category of a new tag" do
            post = create(:post, tag_string: "char:chen")
            tag = Tag.find_by_name("chen")

            assert_equal(Tag.categories.character, tag.category)
            assert_equal(0, tag.versions.count)
            assert_equal(1, post.tag_count_character)
            assert_equal(0, post.tag_count_general)
          end

          should "change the category of an existing tag" do
            user = create(:user)
            tag = create(:tag, name: "hoge", post_count: 1)
            post = as(user) { create(:post, tag_string: "char:hoge") }

            assert_equal(Tag.categories.character, tag.reload.category)
            assert_equal(1, post.tag_count_character)
            assert_equal(0, post.tag_count_general)

            assert_equal(2, tag.versions.count)
            assert_equal(1, tag.first_version.version)
            assert_nil(tag.first_version.updater)
            assert_nil(tag.first_version.previous_version)
            assert_equal(Tag.categories.general, tag.first_version.category)

            assert_equal(2, tag.last_version.version)
            assert_equal(user, tag.last_version.updater)
            assert_equal(tag.first_version, tag.last_version.previous_version)
            assert_equal(Tag.categories.character, tag.last_version.category)
          end

          should "not change the category of a tag that's too large for a member" do
            tag = create(:tag, name: "hoge", post_count: 50)
            as(create(:member_user)) { create(:post, tag_string: "char:hoge") }

            assert_equal(Tag.categories.general, tag.reload.category)
          end

          should "change the category of a tag that's small enough for a builder" do
            tag = create(:tag, name: "hoge", post_count: 200)
            as(create(:builder_user)) { create(:post, tag_string: "char:hoge") }

            assert_equal(Tag.categories.character, tag.reload.category)
          end

          should "not change the category of a tag that's too large for a builder" do
            tag = create(:tag, name: "hoge", post_count: 201)
            as(create(:builder_user)) { create(:post, tag_string: "char:hoge") }

            assert_equal(Tag.categories.general, tag.reload.category)
          end

          should "change the category of a large tag for an admin" do
            tag = create(:tag, name: "hoge", post_count: 201)
            as(create(:admin_user)) { create(:post, tag_string: "char:hoge") }

            assert_equal(Tag.categories.character, tag.reload.category)
          end

          should "update the tag category counts for all posts with the tag" do
            post1 = create(:post, tag_string: "chen")
            post2 = create(:post, tag_string: "chen")

            assert_equal(1, post1.tag_count_general)
            assert_equal(0, post1.tag_count_character)
            assert_equal(1, post2.tag_count_general)
            assert_equal(0, post2.tag_count_character)

            post1.update!(tag_string: "char:chen")
            perform_enqueued_jobs(only: UpdateTagCategoryPostCountsJob)
            post1.reload
            post2.reload

            assert_equal(0, post1.tag_count_general)
            assert_equal(1, post1.tag_count_character)
            assert_equal(0, post2.tag_count_general)
            assert_equal(1, post2.tag_count_character)
          end

          should "not change the category for an aliased tag" do
            create(:tag_alias, antecedent_name: "hoge", consequent_name: "moge")
            post = create(:post, tag_string: "char:hoge")

            assert_equal(["moge"], post.tag_array)
            assert_equal(Tag.categories.general, Tag.find_by_name("moge").category)
            assert_equal(Tag.categories.general, Tag.find_by_name("hoge").category)
            assert_equal(0, post.tag_count_character)
            assert_equal(1, post.tag_count_general)
          end

          should "not raise an exception for an invalid tag name" do
            post = create(:post, tag_string: "tagme char:copy:blah")

            assert_match(/Couldn't add tag: 'copy:blah' cannot begin with 'copy:'/, post.warnings[:base].join("\n"))
            assert_equal(["tagme"], post.tag_array)
            assert_equal(false, Tag.exists?(name: "copy:blah"))
            assert_equal(0, post.tag_count_character)
            assert_equal(0, post.tag_count_copyright)
            assert_equal(1, post.tag_count_general)
          end

          should "not raise an exception for char:newpool:blah" do
            post = create(:post, tag_string: "tagme char:newpool:blah")

            assert_match(/Couldn't add tag: 'newpool:blah' cannot begin with 'newpool:'/, post.warnings[:base].join("\n"))
            assert_equal(["tagme"], post.tag_array)
            assert_equal(false, Tag.exists?(name: "newpool:blah"))
            assert_equal(0, post.tag_count_character)
            assert_equal(1, post.tag_count_general)
          end

          should "not raise an exception for char:newfavgroup:blah" do
            post = create(:post, tag_string: "tagme char:newfavgroup:blah")

            assert_match(/Couldn't add tag: 'newfavgroup:blah' cannot begin with 'newfavgroup:'/i, post.warnings[:base].join("\n"))
            assert_equal(["tagme"], post.tag_array)
            assert_equal(false, Tag.exists?(name: "newfavgroup:blah"))
            assert_equal(0, post.tag_count_character)
            assert_equal(1, post.tag_count_general)
          end
        end

        context "for a wildcard implication" do
          setup do
            @post = create(:post, tag_string: "char:someone_(cosplay) test_school_uniform")
            @tags = @post.tag_array
          end

          should "add the cosplay tag" do
            assert(@tags.include?("cosplay"))
          end

          should "add the school_uniform tag" do
            assert(@tags.include?("school_uniform"))
          end

          should "create the tag" do
            assert(Tag.exists?(name: "someone_(cosplay)"), "expected 'someone_(cosplay)' tag to be created")
            assert(Tag.exists?(name: "someone_(cosplay)", category: 4), "expected 'someone_(cosplay)' tag to be created as character")
            assert(Tag.exists?(name: "someone", category: 4), "expected 'someone' tag to be created")
            assert(Tag.exists?(name: "school_uniform", category: 0), "expected 'school_uniform' tag to be created")
          end

          should "apply aliases when the character tag is added" do
            create(:tag, name: "jim", category: Tag.categories.general)
            create(:tag, name: "james", category: Tag.categories.character)
            create(:tag_alias, antecedent_name: "jim", consequent_name: "james")

            @post.add_tag("jim_(cosplay)")
            @post.save

            assert_equal(false, @post.has_tag?("jim_(cosplay)"))
            assert_equal(false, @post.has_tag?("james_(cosplay)"))
            assert_equal(false, @post.has_tag?("jim"))
            assert_equal(false, @post.has_tag?("james"))
            assert_match(/'jim_\(cosplay\)' is not allowed because 'jim' is aliased to 'james'/, @post.warnings.full_messages.join)
          end

          should "apply implications after the character tag is added" do
            create(:tag, name: "jimmy", category: Tag.categories.character)
            create(:tag, name: "jim", category: Tag.categories.character)
            create(:tag_implication, antecedent_name: "jimmy", consequent_name: "jim")
            @post.add_tag("jimmy_(cosplay)")
            @post.save

            assert(@post.has_tag?("jim"), "expected 'jimmy' to imply 'jim'")
          end
        end

        context "for a parent" do
          setup do
            @parent = create(:post)
          end

          should "update the parent relationships for both posts" do
            @post.update(tag_string: "aaa parent:#{@parent.id}")
            @post.reload
            @parent.reload
            assert_equal(@parent.id, @post.parent_id)
            assert(@parent.has_children?)
          end

          should "not allow self-parenting" do
            @post.update(tag_string: "parent:#{@post.id}")
            assert_equal(["Post cannot have itself as a parent"], @post.errors[:base])
          end

          should "not allow parent IDs that don't exist" do
            @post.update(parent: @parent)
            assert_equal(@parent.id, @post.parent_id)

            @post.update(tag_string: "test parent:999999999")
            assert_equal(["post does not exist"], @post.errors[:parent])
            assert_equal("tag1 tag2", @post.reload.tag_string)
            assert_equal(@parent.id, @post.parent_id)
          end

          should "clear the parent with parent:none" do
            @post.update(parent_id: @parent.id)
            assert_equal(@parent.id, @post.parent_id)

            @post.update(tag_string: "parent:none")
            assert_nil(@post.parent_id)
          end

          should "clear the parent with parent:0" do
            @post.update(parent_id: @parent.id)
            assert_equal(@parent.id, @post.parent_id)

            @post.update(tag_string: "parent:0")
            assert_nil(@post.parent_id)
          end

          should "clear the parent with -parent:1234" do
            @post.update(parent_id: @parent.id)
            assert_equal(@parent.id, @post.parent_id)

            @post.update(tag_string: "-parent:#{@parent.id}")
            assert_nil(@post.parent_id)
          end

          should "not clear the parent with -parent:1234 if the post has a different parent" do
            @post.update!(parent_id: @parent.id)
            @post.update!(tag_string: "-parent:#{create(:post).id}")

            assert_equal(@parent.id, @post.reload.parent_id)
          end

          should "swap the parent and child when setting the parent to the child" do
            parent = create(:post)
            child = create(:post, parent: parent)
            parent.update!(tag_string: "parent:#{child.id}")

            assert_equal(child.reload.id, parent.reload.parent_id)
            assert_nil(child.parent_id)
            assert_equal(false, parent.has_children?)
            assert_equal(true, child.has_children?)
          end

          should "not update the child if updating the parent fails" do
            parent = create(:post)
            child = create(:post, parent: parent)
            parent.update(rating: "does_not_exist", tag_string: "parent:#{child.id}")

            assert_equal(true, parent.errors.present?)
            assert_nil(parent.reload.parent_id)
            assert_equal(parent.id, child.parent_id)
          end
        end

        context "for a favgroup" do
          setup do
            @favgroup = create(:favorite_group, creator: @user)
            @post = create(:post, tag_string: "aaa favgroup:#{@favgroup.id}")
          end

          should "add the post to the favgroup" do
            assert_equal(1, @favgroup.reload.post_count)
            assert_equal(true, @favgroup.contains?(@post.id))
          end

          should "show a warning when the favgroup already contains the post" do
            @post.update(tag_string: "aaa favgroup:#{@favgroup.id}")

            assert_equal([@post.id], @favgroup.reload.post_ids)
            assert_includes(@post.warnings.full_messages, "Couldn't add post to favgroup ##{@favgroup.id}: Favgroup already contains post #{@post.id}")
          end

          should "not show a warning when the metatag is repeated" do
            favgroup = create(:favorite_group, creator: @user)
            @post.update(tag_string: "aaa favgroup:#{favgroup.id} favgroup:#{favgroup.name} newfavgroup:#{favgroup.name}")

            assert_equal([@post.id], favgroup.reload.post_ids)
            assert_no_match(/Couldn't add post/, @post.warnings.full_messages.join)
          end

          should "show the same warning when the favgroup doesn't exist or belongs to someone else" do
            favgroup = create(:favorite_group, creator: create(:gold_user), is_public: false)
            pool = create(:pool)

            @post.update(tag_string: "aaa favgroup:does_not_exist -favgroup:does_not_exist pool:#{pool.id}")
            assert_includes(@post.warnings.full_messages, "Couldn't add post to favgroup: Favgroup not found")
            assert_includes(@post.warnings.full_messages, "Couldn't remove post from favgroup: Favgroup not found")
            assert_equal([@post.id], pool.reload.post_ids)

            @post.warnings.clear
            @post.update(tag_string: "aaa favgroup:#{favgroup.id} -favgroup:#{favgroup.id}")
            assert_includes(@post.warnings.full_messages, "Couldn't add post to favgroup: Favgroup not found")
            assert_includes(@post.warnings.full_messages, "Couldn't remove post from favgroup: Favgroup not found")
            assert_equal([], favgroup.reload.post_ids)
          end

          should "remove the post from the favgroup" do
            @post.update(tag_string: "-favgroup:#{@favgroup.id}")

            assert_equal(0, @favgroup.reload.post_count)
            assert_equal(false, @favgroup.contains?(@post.id))
          end
        end

        context "for a pool" do
          should "add the post to the pool by id" do
            @pool = create(:pool)
            @post = create(:post, tag_string: "aaa pool:#{@pool.id}")
            assert_equal([@post.id], @pool.reload.post_ids)
          end

          should "not allow a pool to exceed its max post limit when adding via pool:id" do
            PoolVersion.stubs(:enabled?).returns(false)
            @pool = create(:pool, post_ids: (1..Pool::MAX_POST_COUNT).map(&:-@))
            @post = create(:post)

            @post.update(tag_string: "aaa pool:#{@pool.id}")

            assert_equal(Pool::MAX_POST_COUNT, @pool.reload.post_count)
            assert_not_includes(@pool.reload.post_ids, @post.id)
            assert_includes(@post.warnings.full_messages, "Couldn't add post to pool ##{@pool.id}: Post ids can't have more than #{Pool::MAX_POST_COUNT} posts")
          end

          should "show a warning when the pool is deleted" do
            pool = create(:pool, name: "abc", is_deleted: true)

            @post.update(tag_string: "aaa pool:#{pool.id}")
            assert_includes(@post.warnings.full_messages, "Couldn't add post to pool ##{pool.id}: You can't add posts to a deleted pool")

            @post.warnings.clear
            @post.update(tag_string: "aaa pool:abc")
            assert_includes(@post.warnings.full_messages, "Couldn't add post to pool ##{pool.id}: You can't add posts to a deleted pool")

            assert_equal([], pool.reload.post_ids)
          end

          should "show a warning when the pool doesn't exist" do
            @post.update(tag_string: "aaa pool:does_not_exist")
            assert_includes(@post.warnings.full_messages, "Couldn't add post to pool: Pool not found")

            @post.warnings.clear
            @post.update(tag_string: "aaa pool:0")
            assert_includes(@post.warnings.full_messages, "Couldn't add post to pool: Pool not found")

            @post.warnings.clear
            @post.update(tag_string: "aaa -pool:does_not_exist")
            assert_includes(@post.warnings.full_messages, "Couldn't remove post from pool: Pool not found")
          end

          should "not save the edit if it has too many metatags" do
            pool = create(:pool)

            stub_const(Post, :MAX_METATAGS, 2) do
              @post.update(tag_string: "aaa pool:#{pool.id} pool:does_not_exist_1 pool:does_not_exist_2")
            end

            assert_equal(["You can't use more than 2 metatags like pool: or favgroup: in one edit"], @post.errors.full_messages)
            assert_equal([], pool.reload.post_ids)
          end

          should "apply repeated metatags in order" do
            pool = create(:pool)
            @post.update(tag_string: "aaa pool:#{pool.id} -pool:#{pool.id} pool:#{pool.id}")

            assert_equal([@post.id], pool.reload.post_ids)
          end

          should "remove the post from the pool by id" do
            @pool = create(:pool, post_ids: [@post.id])
            @post.update!(tag_string: "aaa -pool:#{@pool.id}")

            assert_equal([], @pool.reload.post_ids)
          end

          should "add the post to the pool by name" do
            @pool = create(:pool, name: "abc")
            @post.update(tag_string: "aaa pool:abc")

            assert_equal([@post.id], @pool.reload.post_ids)
          end

          should "not treat * in the pool name as a wildcard" do
            @pool = create(:pool, name: "abc", post_ids: [@post.id])
            @post.update(tag_string: "aaa pool:ab* -pool:ab*")

            assert_equal([@post.id], @pool.reload.post_ids)
          end

          should "remove the post from the pool by name" do
            @pool = create(:pool, name: "abc", post_ids: [@post.id])
            @post.update(tag_string: "aaa -pool:abc")

            assert_equal([], @pool.reload.post_ids)
          end

          should "remove the post from a deleted pool, but not add it back" do
            @pool = create(:pool, post_ids: [@post.id], is_deleted: true)

            @post.update(tag_string: "aaa -pool:#{@pool.id}")
            assert_equal([], @pool.reload.post_ids)

            @post.update(tag_string: "aaa pool:#{@pool.id}")
            assert_equal([], @pool.reload.post_ids)
          end

          should "remove the post from all pools with pool:none" do
            @pool1 = create(:pool, post_ids: [@post.id])
            @pool2 = create(:pool, post_ids: [@post.id])

            @post.update(tag_string: "aaa pool:none")

            assert_equal([], @pool1.reload.post_ids)
            assert_equal([], @pool2.reload.post_ids)
          end
        end

        context "for the newpool: metatag" do
          should "create a new pool and add the post to that pool" do
            @post.update(tag_string: "aaa newpool:abc")
            @pool = Pool.find_by_name("abc")

            assert_not_nil(@pool)
            assert_equal([@post.id], @pool.post_ids)
          end

          should "show a warning when the pool can't be created" do
            @post.update(tag_string: "aaa newpool:foo,bar newpool:foo_bar")

            assert_includes(@post.warnings.full_messages, "Couldn't create pool: Name cannot contain commas")
            assert_equal([@post.id], Pool.find_by_name("foo_bar").post_ids)
          end

          should "show a warning when an existing pool with the same name is deleted" do
            pool = create(:pool, name: "abc", is_deleted: true)
            @post.update(tag_string: "aaa newpool:abc")

            assert_equal([], pool.reload.post_ids)
            assert_includes(@post.warnings.full_messages, "Couldn't add post to pool ##{pool.id}: You can't add posts to a deleted pool")
          end

          should "not strip special characters from the name" do
            @post.update(tag_string: "aaa newpool:ichigo_100%")

            assert(Pool.exists?(name: "ichigo_100%"))
          end

          should "parse a double-quoted name" do
            @post.update(tag_string: 'aaa newpool:"foo bar baz" bbb')
            @pool = Pool.find_by_name("foo_bar_baz")

            assert_not_nil(@pool)
            assert_equal([@post.id], @pool.post_ids)
            assert_equal("aaa bbb", @post.tag_string)
          end

          should "parse a single-quoted name" do
            @post.update(tag_string: "aaa newpool:'foo bar baz' bbb")
            @pool = Pool.find_by_name("foo_bar_baz")

            assert_not_nil(@pool)
            assert_equal([@post.id], @pool.post_ids)
            assert_equal("aaa bbb", @post.tag_string)
          end

          should "parse a name with backslash-escaped spaces" do
            @post.update(tag_string: "aaa newpool:foo\\ bar\\ baz bbb")
            @pool = Pool.find_by_name("foo_bar_baz")

            assert_not_nil(@pool)
            assert_equal([@post.id], @pool.post_ids)
            assert_equal("aaa bbb", @post.tag_string)
          end

          should "parse trailing backslash-escaped spaces correctly" do
            @post.update!(tag_string: " a b c ")
            assert_equal("a b c", @post.tag_string)

            @post.update!(tag_string: 'newpool:b123\  a')
            assert_equal("a", @post.tag_string)
            assert_equal("b123", Pool.last.name)

            @post.update!(tag_string: 'a newpool:c123\ ')
            assert_equal("a", @post.tag_string)
            assert_equal("c123", Pool.last.name)

            @post.update!(tag_string: 'a newpool:d123\  ')
            assert_equal("a", @post.tag_string)
            assert_equal("d123", Pool.last.name)

            @post.update!(tag_string: 'newpool:e\ a')
            assert_equal("tagme", @post.tag_string)
            assert_equal("e_a", Pool.last.name)

            @post.update!(tag_string: "a newpool:f123\\")
            assert_equal("a", @post.tag_string)
            assert_equal("f123\\", Pool.last.name)
          end
        end

        context "for the newfavgroup: metatag" do
          should "create a new favgroup and add the post to that favgroup" do
            @post.update(tag_string: "aaa newfavgroup:abc")
            @favgroup = FavoriteGroup.find_by_name_or_id("abc", @user)

            assert_not_nil(@favgroup)
            assert_equal([@post.id], @favgroup.post_ids)
          end

          should "show a warning when the favgroup can't be created" do
            @post.update(tag_string: "aaa newfavgroup:foo,bar")

            assert_includes(@post.warnings.full_messages, "Couldn't create favgroup: Name cannot contain commas")
          end

          should "show a warning when an existing favgroup with the same name already contains the post" do
            favgroup = create(:favorite_group, creator: @user, name: "abc", post_ids: [@post.id])
            @post.update(tag_string: "aaa newfavgroup:abc")

            assert_equal([@post.id], favgroup.reload.post_ids)
            assert_includes(@post.warnings.full_messages, "Couldn't add post to favgroup ##{favgroup.id}: Favgroup already contains post #{@post.id}")
          end

          should "show the same warning for an unused ID and the ID of someone else's favgroup" do
            favgroup = create(:favorite_group, creator: create(:gold_user), is_public: false)

            @post.update(tag_string: "aaa newfavgroup:#{favgroup.id}")
            assert_includes(@post.warnings.full_messages, "Couldn't create favgroup: Name cannot contain only digits")
            assert_equal([], favgroup.reload.post_ids)

            @post.warnings.clear
            @post.update(tag_string: "aaa newfavgroup:0")
            assert_includes(@post.warnings.full_messages, "Couldn't create favgroup: Name cannot contain only digits")
          end

          should "add the post to an existing favgroup with the same name" do
            @favgroup = create(:favorite_group, creator: @user, name: "abc")

            @post.update(tag_string: "aaa newfavgroup:abc")

            assert_equal([@post.id], @favgroup.reload.post_ids)
          end

          should "parse a double-quoted name" do
            @post.update(tag_string: 'aaa newfavgroup:"foo bar baz" bbb')
            @favgroup = FavoriteGroup.find_by_name_or_id("foo_bar_baz", @user)

            assert_not_nil(@favgroup)
            assert_equal([@post.id], @favgroup.post_ids)
            assert_equal("aaa bbb", @post.tag_string)
          end

          should "not strip special characters from the name" do
            @post.update(tag_string: "aaa newfavgroup:ichigo_100%")

            assert_not_nil(FavoriteGroup.find_by_name_or_id("ichigo_100%", @user))
          end
        end

        context "for a rating" do
          context "that is valid" do
            should "update the rating" do
              @post.update(tag_string: "aaa rating:e")
              assert_equal("e", @post.reload.rating)

              @post.update(tag_string: "aaa rating:q")
              assert_equal("q", @post.reload.rating)

              @post.update(tag_string: "aaa rating:s")
              assert_equal("s", @post.reload.rating)

              @post.update(tag_string: "aaa rating:g")
              assert_equal("g", @post.reload.rating)

              @post.update(tag_string: "aaa rating:E")
              assert_equal("e", @post.reload.rating)
            end

            should "update the rating for a long name" do
              @post.update(tag_string: "aaa rating:explicit")
              assert_equal("e", @post.reload.rating)

              @post.update(tag_string: "aaa rating:questionable")
              assert_equal("q", @post.reload.rating)

              @post.update(tag_string: "aaa rating:sensitive")
              assert_equal("s", @post.reload.rating)

              @post.update(tag_string: "aaa rating:general")
              assert_equal("g", @post.reload.rating)
            end

            should "update the rating for rating:safe" do
              @post.update(tag_string: "aaa rating:safe")
              assert_equal("s", @post.reload.rating)
            end
          end

          context "that is invalid" do
            should "not update the rating" do
              @post.update(tag_string: "aaa rating:z")
              @post.reload
              assert_equal("q", @post.rating)
            end

            should "ignore ratings with Unicode characters" do
              assert_equal(true, @post.update(tag_string: "aaa bbb rating:ſ"))
              @post.reload
              assert_equal("q", @post.rating)
              assert_equal("aaa bbb", @post.tag_string)
            end
          end

          context "when a post is created" do
            should "set the rating" do
              @post = create(:post, tag_string: "tagme rating:e", rating: nil)

              assert_equal("e", @post.rating)
            end
          end
        end

        context "for a fav" do
          should "add/remove the current user to the post's favorite listing" do
            @post.update(tag_string: "aaa fav:self")
            assert_equal(1, @post.reload.score)
            assert_equal(1, @post.favorites.where(user: @user).count)
            assert_equal(1, @post.votes.active.positive.where(user: @user).count)

            @post.update(tag_string: "aaa -fav:self")
            assert_equal(0, @post.reload.score)
            assert_equal(0, @post.favorites.count)
            assert_equal(0, @post.votes.active.positive.where(user: @user).count)
          end

          should "not allow banned users to fav" do
            assert_no_difference("@post.favorites.count") do
              as(create(:banned_user)) { @post.update(tag_string: "aaa fav:self") }
            end

            assert_no_difference("@post.favorites.count") do
              as(create(:banned_user)) { @post.update(tag_string: "aaa -fav:self") }
            end
          end

          should "not allow restricted users to fav" do
            assert_no_difference("@post.favorites.count") do
              as(create(:restricted_user)) { @post.update(tag_string: "aaa fav:self") }
            end

            assert_no_difference("@post.favorites.count") do
              as(create(:restricted_user)) { @post.update(tag_string: "aaa -fav:self") }
            end
          end

          should "not fail when the fav: metatag is used twice" do
            @post.update(tag_string: "aaa fav:self fav:me")
            assert_equal(1, @post.favorites.where(user: @user).count)

            @post.update(tag_string: "aaa -fav:self -fav:me")
            assert_equal(0, @post.favorites.count)
          end
        end

        context "for an upvote or downvote" do
          should "remove the current user's upvote with -upvote:self" do
            @post.update(tag_string: "aaa upvote:self")
            assert_equal(1, @post.reload.score)

            @post.update(tag_string: "aaa -upvote:self")
            assert_equal(0, @post.reload.score)
            assert_equal(0, @post.votes.active.where(user: @user).count)
          end

          should "remove the current user's downvote with -downvote:self" do
            @post.update(tag_string: "aaa downvote:self")
            assert_equal(-1, @post.reload.score)

            @post.update(tag_string: "aaa -downvote:self")
            assert_equal(0, @post.reload.score)
            assert_equal(0, @post.votes.active.where(user: @user).count)
          end

          should "not remove a downvote with -upvote:self" do
            @post.update(tag_string: "aaa downvote:self")
            assert_equal(-1, @post.reload.score)

            @post.update(tag_string: "aaa -upvote:self")
            assert_equal(-1, @post.reload.score)
            assert_equal(1, @post.votes.active.where(user: @user).count)
          end

          should "not remove an upvote with -downvote:self" do
            @post.update(tag_string: "aaa upvote:self")
            assert_equal(1, @post.reload.score)

            @post.update(tag_string: "aaa -downvote:self")
            assert_equal(1, @post.reload.score)
            assert_equal(1, @post.votes.active.where(user: @user).count)
          end

          should "do nothing if the user hasn't voted" do
            @post.update(tag_string: "aaa -upvote:self")
            assert_equal(0, @post.reload.score)

            @post.update(tag_string: "aaa -downvote:self")
            assert_equal(0, @post.reload.score)
          end
        end

        context "for a child" do
          should "add children with child:ids" do
            @children = create_list(:post, 3, parent: nil)
            @post.update(tag_string: "aaa child:#{@children.map(&:id).join(",")}")

            assert_equal(true, @post.reload.has_children?)
            assert_equal(@post.id, @children[0].reload.parent_id)
            assert_equal(@post.id, @children[1].reload.parent_id)
            assert_equal(@post.id, @children[2].reload.parent_id)
          end

          should "not make the post's parent a child with parent:id child:id" do
            @other = create(:post)
            @post.update(tag_string: "aaa parent:#{@other.id} child:#{@other.id}")

            assert_equal(@other.id, @post.reload.parent_id)
            assert_nil(@other.reload.parent_id)
          end

          should "not add children with child:any or ranges" do
            @other = create(:post)
            @post.update(tag_string: "aaa child:any child:>0 child:#{@other.id}.. child:#{@other.id}..#{@other.id}")

            assert_equal(false, @post.reload.has_children?)
            assert_nil(@other.reload.parent_id)
          end

          should "remove children with -child:ids" do
            @children = create_list(:post, 3, parent: @post)
            @post.update(tag_string: "aaa -child:#{@children.first.id}")

            assert_equal(true, @post.reload.has_children?)
            assert_nil(@children[0].reload.parent_id)
            assert_equal(@post.id, @children[1].reload.parent_id)
            assert_equal(@post.id, @children[2].reload.parent_id)
          end

          should "remove all children with child:none" do
            @children = create_list(:post, 3, parent: @post)
            @post.update!(tag_string: "aaa child:none")

            assert_equal(false, @post.reload.has_children?)
            assert_nil(@children[0].reload.parent_id)
            assert_nil(@children[1].reload.parent_id)
            assert_nil(@children[2].reload.parent_id)
          end

          should "save the rest of the edit with invalid child:ids or -child:ids" do
            @children = create_list(:post, 3, parent: @post)

            assert_nothing_raised { @post.update!(tag_string: "aaa bbb child:foo") }
            assert_equal("aaa bbb", @post.reload.tag_string)

            assert_nothing_raised { @post.update!(tag_string: "aaa ccc -child:#{@children[0].id},bar") }
            assert_equal("aaa ccc", @post.reload.tag_string)
            assert_equal(@post.id, @children[0].reload.parent_id)
          end

          should "apply the metatags after an invalid -child:id" do
            @post.update!(tag_string: "aaa -child:foo upvote:self")

            assert_equal(1, @post.votes.active.positive.where(user: @user).count)
          end

          should "not add children with child:" do
            @children = create_list(:post, 3, parent: nil)
            @post.update(tag_string: "aaa child:")

            assert_equal(false, @post.reload.has_children?)
            assert_nil(@children[0].reload.parent_id)
            assert_nil(@children[1].reload.parent_id)
            assert_nil(@children[2].reload.parent_id)
          end

          should "not remove children with -child:" do
            @children = create_list(:post, 3, parent: @post)
            @post.update!(tag_string: "aaa -child:")

            assert_equal(true, @post.reload.has_children?)
            assert_equal(@post, @children[0].reload.parent)
            assert_equal(@post, @children[1].reload.parent)
            assert_equal(@post, @children[2].reload.parent)
          end
        end

        context "for status:active" do
          should "approve the post if the user has permission" do
            as(create(:approver)) do
              @post.update!(is_pending: true)
              @post.update(tag_string: "aaa status:active")
            end

            assert_equal(false, @post.reload.is_pending?)
          end

          should "not approve the post if the user is doesn't have permission" do
            @post.update!(is_pending: true)

            assert_no_difference("@post.approvals.count") do
              @post.update(tag_string: "aaa status:active")
            end

            assert_equal(true, @post.reload.is_pending?)
          end
        end

        context "for a metatag that fails" do
          should "show a warning and apply the rest of the metatags if the user doesn't have permission" do
            pool = create(:pool)
            @post.update(tag_string: "aaa status:banned pool:#{pool.id}")

            assert_includes(@post.warnings.full_messages, "Couldn't apply status: metatag: You don't have permission")
            assert_equal(false, @post.reload.is_banned?)
            assert_equal([@post.id], pool.reload.post_ids)
          end

          should "apply the rest of the metatags after a status that can't be set on existing posts" do
            pool = create(:pool)
            @post.update(tag_string: "aaa status:pending pool:#{pool.id}")

            assert_equal(false, @post.reload.is_pending?)
            assert_equal([@post.id], pool.reload.post_ids)
          end

          should "show a warning and apply the rest of the metatags if the change isn't valid" do
            pool = create(:pool)

            as(create(:approver)) do
              @post.update!(is_pending: true)
              @post.update(tag_string: "aaa disapproved:bad_reason status:active status:active pool:#{pool.id}")
            end

            assert_includes(@post.warnings.full_messages, "Couldn't apply disapproved: metatag: Reason is not included in the list")
            assert_includes(@post.warnings.full_messages.join, "Couldn't apply status: metatag: Post is already active and cannot be approved")
            assert_equal(0, @post.disapprovals.count)
            assert_equal(true, @post.reload.is_active?)
            assert_equal([@post.id], pool.reload.post_ids)
          end
        end

        context "for status:banned" do
          should "ban the post if the user has permission" do
            as(create(:approver)) do
              @post.update(tag_string: "aaa status:banned")
            end

            assert_equal(true, @post.reload.is_banned?)
          end

          should "not ban the post if the user doesn't have permission" do
            assert_no_changes("@post.reload.is_banned?") do
              @post.update(tag_string: "aaa status:banned")
            end

            assert_equal(false, @post.reload.is_banned?)
          end

          should "not ban the post if status:banned is contained in a source string" do
            as(create(:approver)) do
              @post.update(tag_string: 'aaa source:"status:banned"')
            end

            assert_equal(false, @post.reload.is_banned?)
          end
        end

        context "for -status:banned" do
          should "unban the post if the user has permission" do
            as(create(:approver)) do
              @post.update!(is_banned: true)
              @post.update(tag_string: "aaa -status:banned")
            end

            assert_equal(false, @post.reload.is_banned?)
          end

          should "not unban the post if the user doesn't have permission" do
            @post.update!(is_banned: true)

            assert_no_changes("@post.reload.is_banned?") do
              @post.update(tag_string: "aaa -status:banned")
            end

            assert_equal(true, @post.reload.is_banned?)
          end
        end

        context "for disapproved:<reason>" do
          should "disapprove the post if the user has permission" do
            @user = create(:approver)

            as(@user) do
              @post.update!(is_pending: true)
              @post.update(tag_string: "aaa disapproved:disinterest")
            end

            assert_equal(@post.id, PostDisapproval.last.post_id)
            assert_equal(@user.id, PostDisapproval.last.user_id)
            assert_equal("disinterest", PostDisapproval.last.reason)
          end

          should "not disapprove the post if the user is doesn't have permission" do
            assert_no_difference("@post.disapprovals.count") do
              @post.update!(is_pending: true)
              @post.update(tag_string: "aaa disapproved:disinterest")
            end

            assert_equal(0, @post.disapprovals.count)
          end

          should "not allow disapproving active posts" do
            assert_no_difference("@post.disapprovals.count") do
              @post.update(tag_string: "aaa disapproved:disinterest")
            end

            assert_equal(0, @post.disapprovals.count)
          end

          should "update the reason if the post was already disapproved by the same user with a different reason" do
            @user = create(:approver)

            as(@user) do
              @post.update!(is_pending: true)
              @post.update(tag_string: "aaa disapproved:disinterest")

              assert_no_difference("@post.disapprovals.count") do
                @post.update(tag_string: "aaa disapproved:poor_quality")
              end
            end

            assert_equal("poor_quality", PostDisapproval.last.reason)
          end
        end

        context "for a source" do
          should "set the source with source:foo_bar_baz" do
            @post.update(tag_string: "source:foo_bar_baz")
            assert_equal("foo_bar_baz", @post.source)
          end

          should 'set the source with source:"foo bar baz"' do
            @post.update(tag_string: 'aaa source:"foo bar baz" bbb')
            assert_equal("foo bar baz", @post.source)
            assert_equal("aaa bbb non-web_source", @post.tag_string)
          end

          should "set the source with source:'foo bar baz'" do
            @post.update(tag_string: "aaa source:'foo bar baz' bbb")
            assert_equal("foo bar baz", @post.source)
            assert_equal("aaa bbb non-web_source", @post.tag_string)
          end

          should "set the source with source:foo\\ bar\\ baz" do
            @post.update(tag_string: "aaa source:foo\\ bar\\ baz bbb")
            assert_equal("foo bar baz", @post.source)
            assert_equal("aaa bbb non-web_source", @post.tag_string)
          end

          should "set a source ending in a backslash with a quoted value" do
            @post.update(tag_string: 'aaa source:"foo\\\\" bbb')
            assert_equal("foo\\", @post.source)
            assert_equal("aaa bbb non-web_source", @post.tag_string)

            @post.update(tag_string: "aaa source:'foo\\\\' bbb")
            assert_equal("foo\\", @post.source)

            @post.update(tag_string: 'aaa source:"foo \\"bar\\" \\\\baz" bbb')
            assert_equal('foo "bar" \\baz', @post.source)
          end

          should 'strip the source with source:"  foo bar baz  "' do
            @post.update(tag_string: 'source:"  foo bar baz  "')
            assert_equal("foo bar baz", @post.source)
          end

          should 'set the source with source:foo\u3000bar' do
            @post.update(tag_string: "source:foo\u3000bar")
            assert_equal("foo", @post.source)
            assert_equal("bar non-web_source", @post.tag_string)
          end

          should "clear the source with source:none" do
            @post.update(source: "foobar")
            @post.update(tag_string: "source:none")
            assert_equal("", @post.source)
          end

          should "give priority to the source: metatag over the source field" do
            @post.update(tag_string: "source:me", source: "I made it up")
            assert_equal("me", @post.source)
          end

          should "set the pixiv id with source:https://img18.pixiv.net/img/evazion/14901720.png" do
            @post.update(tag_string: "source:https://img18.pixiv.net/img/evazion/14901720.png")
            assert_equal("https://img18.pixiv.net/img/evazion/14901720.png", @post.source)
            assert_equal(14_901_720, @post.pixiv_id)
          end

          should "validate the max source length" do
            @post.update(source: "X" * 1201)

            assert_equal(false, @post.valid?)
            assert_equal(["is too long (maximum is 1200 characters)"], @post.errors[:source])
          end

          should "validate the maximum number of tags" do
            stub_const(Post, :MAX_TAG_COUNT, 3) do
              @post.update(tag_string: "a b c d")

              assert_equal(false, @post.valid?)
              assert_equal(["Post cannot have more than 3 tags"], @post.errors[:base])
            end
          end
        end

        context "of" do
          setup do
            @gold = create(:gold_user)
          end

          context "upvote:self or downvote:self" do
            context "by a member" do
              should "upvote the post" do
                assert_difference("PostVote.count") do
                  @post.update(tag_string: "upvote:self")
                end

                assert_equal(1, @post.reload.score)
              end

              should "downvote the post" do
                assert_difference("PostVote.count") do
                  @post.update(tag_string: "downvote:self")
                end

                assert_equal(-1, @post.reload.score)
              end
            end

            context "by a gold user" do
              should "upvote the post" do
                as(create(:gold_user)) do
                  @post.update(tag_string: "tag1 tag2 upvote:self")
                  assert_equal(false, @post.errors.any?)
                  assert_equal(1, @post.score)
                end
              end

              should "downvote the post" do
                as(create(:gold_user)) do
                  @post.update(tag_string: "tag1 tag2 downvote:self")
                  assert_equal(false, @post.errors.any?)
                  assert_equal(-1, @post.score)
                end
              end
            end
          end
        end
      end

      context "tagged with a negated tag" do
        should "remove the tag if present" do
          @post.update(tag_string: "aaa bbb ccc")
          @post.update(tag_string: "aaa bbb ccc -bbb")
          @post.reload
          assert_equal("aaa ccc", @post.tag_string)
        end

        should "resolve aliases before removing negated tags" do
          create(:tag_alias, antecedent_name: "female_focus", consequent_name: "female")

          @post.update!(tag_string: "blah female_focus -female")
          assert_equal("blah", @post.tag_string)

          @post.update!(tag_string: "blah female_focus -female_focus")
          assert_equal("blah", @post.tag_string)
        end

        should "resolve abbreviations" do
          create(:tag, name: "hair_ribbon", post_count: 300_000)
          create(:tag, name: "hakurei_reimu", post_count: 50_000)

          @post.update!(tag_string: "aaa hair_ribbon hakurei_reimu")
          assert_equal("aaa hair_ribbon hakurei_reimu", @post.reload.tag_string)

          @post.update!(tag_string: "aaa hair_ribbon hakurei_reimu -/hr")
          assert_equal("aaa hakurei_reimu", @post.reload.tag_string)
        end

        should "remove the tag when it has a category prefix" do
          @post.update!(tag_string: "aaa bbb ccc ddd")
          @post.update!(tag_string: "-char:bbb aaa bbb ccc ddd")
          assert_equal("aaa ccc ddd", @post.reload.tag_string)
        end
      end

      context "tagged with a term that can't be parsed" do
        should "keep the tags after a negated metatag that can't be negated" do
          @post.update!(tag_string: "aaa bbb ccc ddd")
          @post.update!(tag_string: "aaa -rating:s bbb -source:x ccc -newpool:x ddd")
          assert_equal("aaa bbb ccc ddd", @post.reload.tag_string)
        end

        should "keep the tags after a metatag with an unclosed quote" do
          @post.update!(tag_string: "aaa bbb ccc ddd")
          @post.update!(tag_string: %{aaa source:"xxx bbb ccc ddd})
          assert_equal("aaa bbb ccc ddd", @post.reload.tag_string)
          assert_match(/Couldn't add tag: 'source:"xxx' cannot begin with 'source:'/, @post.warnings[:base].join("\n"))
        end

        should "keep the tags after a lone '-'" do
          @post.update!(tag_string: "aaa bbb ccc ddd")
          @post.update!(tag_string: "aaa - bbb ccc -gen: ddd")
          assert_equal("aaa bbb ccc ddd", @post.reload.tag_string)
        end

        # 'ſ' (U+017F LATIN SMALL LETTER LONG S) case folds to 's'.
        should "treat metatags that only match because of Unicode case folding as regular tags" do
          @post.update!(tag_string: "aaa bbb")
          @post.update!(tag_string: "aaa bbb ſtatus:active -ſource:x ſource:y -artiſt:aaa")
          assert_equal("aaa bbb", @post.reload.tag_string)
          assert_match(/Couldn't add tag: 'ſtatus:active' must consist of only ASCII characters/, @post.warnings[:base].join("\n"))
          assert_match(/Couldn't add tag: 'ſource:y' must consist of only ASCII characters/, @post.warnings[:base].join("\n"))
        end
      end

      context "tagged with uppercase metatags" do
        should "parse them the same as lowercase metatags" do
          @post.update!(tag_string: "aaa bbb")
          @post.update!(tag_string: "-CHAR:aaa bbb CHAR:ccc RATING:e")
          assert_equal("bbb ccc", @post.reload.tag_string)
          assert_equal("e", @post.rating)
          assert_equal(Tag.categories.character, Tag.find_by_name("ccc").category)
        end
      end

      should "only have metatag names made of lowercase letters, numbers, and underscores, with an optional leading '-'" do
        assert_equal([], PostEdit::METATAGS.grep_v(/\A-?[a-z0-9_]+\z/))
      end

      context "a static image tagged with animated_gif" do
        should "remove the tag" do
          @media_asset = create(:media_asset, file: "test/files/gif/test-static-32x32.gif")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme animated animated_gif")
          assert_equal("tagme", @post.tag_string)
        end
      end

      context "a static image tagged with animated_png" do
        should "remove the tag" do
          @media_asset = create(:media_asset, file: "test/files/png/test.png")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme animated animated_png")
          assert_equal("tagme", @post.tag_string)
        end
      end

      context "an animated gif missing the animated_gif tag" do
        should "automatically add the animated_gif tag" do
          @media_asset = MediaAsset.upload!("test/files/gif/test-animated-86x52.gif")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("animated animated_gif tagme", @post.tag_string)
        end
      end

      context "an animated png missing the animated_png tag" do
        should "automatically add the animated_png tag" do
          @media_asset = MediaAsset.upload!("test/files/apng/normal-256x256.png")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("animated animated_png tagme", @post.tag_string)
        end
      end

      context "a static image tagged with animated_webp" do
        should "remove the tag" do
          @media_asset = create(:media_asset, file: "test/files/webp/test.webp")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme animated animated_webp")
          assert_equal("tagme", @post.tag_string)
        end
      end

      context "an animated webp missing the animated_webp tag" do
        should "automatically add the animated_webp tag" do
          @media_asset = MediaAsset.upload!("test/files/webp/nyancat.webp")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("animated animated_webp tagme", @post.tag_string)
        end
      end

      context "a greyscale image missing the greyscale tag" do
        should "automatically add the greyscale tag for a monochrome JPEG file" do
          @media_asset = MediaAsset.upload!("test/files/jpg/test-grey-no-profile.jpg")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("greyscale tagme", @post.tag_string)
        end

        should "automatically add the greyscale tag for a monochrome AVIF file" do
          @media_asset = MediaAsset.upload!("test/files/avif/fox.profile0.8bpc.yuv420.monochrome.avif")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("greyscale tagme", @post.tag_string)
        end
      end

      context "an exif-rotated image missing the exif_rotation tag" do
        should "automatically add the exif_rotation tag" do
          @media_asset = MediaAsset.upload!("test/files/jpg/test-rotation-90cw.jpg")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("exif_rotation tagme", @post.tag_string)
        end
      end

      context "a PNG with a valid exif orientation flag" do
        should "automatically add the exif_rotation tag" do
          @media_asset = MediaAsset.upload!("test/files/png/test-rotation-good-chunk.png")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("exif_rotation tagme", @post.tag_string)
        end
      end

      context "a PNG with an invalid exif orientation flag" do
        should "not add the exif_rotation tag" do
          @media_asset = MediaAsset.upload!("test/files/png/test-rotation-bad-chunk.png")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("tagme", @post.tag_string)
        end
      end

      context "a non-repeating GIF missing the non-repeating_animation tag" do
        should "automatically add the non-repeating_animation tag" do
          @media_asset = MediaAsset.upload!("test/files/gif/test-animated-86x52-loop-1.gif")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("animated animated_gif non-repeating_animation tagme", @post.tag_string)

          @media_asset = MediaAsset.upload!("test/files/gif/test-animated-86x52-loop-2.gif")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("animated animated_gif non-repeating_animation tagme", @post.tag_string)
        end
      end

      context "a silent video with the sound tag" do
        should "automatically remove the sound tag" do
          @media_asset = MediaAsset.upload!("test/files/mp4/test-silent-audio.mp4")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "sound")
          assert_equal("animated", @post.tag_string)
        end
      end

      context "an audible video without the sound tag" do
        should "automatically add the sound tag" do
          @media_asset = MediaAsset.upload!("test/files/mp4/test-audio.mp4")
          @post.update!(md5: @media_asset.md5)
          @post.reload.update!(tag_string: "tagme")
          assert_equal("animated sound tagme", @post.tag_string)
        end
      end

      context "a Flash file with the sound tag" do
        should "not automatically remove the sound tag" do
          @post = create(:post, file_ext: "swf", media_asset: build(:media_asset, file_ext: "swf"))
          @post.update!(tag_string: "sound")

          assert_equal("flash sound", @post.tag_string)
        end
      end

      context "a post with a non-web source" do
        should "automatically add the non-web_source tag" do
          @post.update!(source: "this was once revealed to me in a dream")
          assert_equal("non-web_source tag1 tag2", @post.tag_string)
        end

        should "remove the non-web_source tag when using the source: metatag" do
          @post.update!(tag_string: "aaa source:me")
          assert_equal("aaa non-web_source", @post.tag_string)

          @post.update!(tag_string: "aaa source:https://www.example.com")
          assert_equal("aaa", @post.tag_string)
        end
      end

      context "a post with a bad_link source" do
        should "add the bad_link tag for known bad sources" do
          @post.update!(source: "https://pbs.twimg.com/media/FQjQA1mVgAMcHLv.jpg:orig")
          assert_equal("bad_link tag1 tag2", @post.tag_string)

          @post.update!(source: "https://media.tumblr.com/570edf684c7eb195d391115f8b18ca55/tumblr_pen2zwt3bK1uh1m9xo1_1280.png")
          assert_equal("bad_link tag1 tag2", @post.tag_string)
        end

        should "remove the bad_link tag for known good sources" do
          @post.update!(tag_string: "bad_link tag1 tag2")
          @post.update!(source: "https://i.pximg.net/img-original/img/2022/04/25/08/03/14/97867015_p0.png")
          assert_equal("tag1 tag2", @post.tag_string)
        end

        should "not add the bad_link tag for unknown sources" do
          @post.update!(source: "https://www.example.com/image.jpg")
          assert_equal("tag1 tag2", @post.tag_string)
        end

        should "not remove the bad_link tag for unknown sources" do
          @post.update!(tag_string: "bad_link tag1 tag2", source: "https://www.example.com/image.jpg")
          assert_equal("bad_link tag1 tag2", @post.tag_string)
        end

        should "not add the bad_link tag for recognized but unhandled sources" do
          @post.update!(tag_string: "tag1 tag2", source: "https://i.etsystatic.com/isbl/ef769d/65460303/isbl_3360x840.65460303_idqpnurw.jpg")
          assert_equal("tag1 tag2", @post.tag_string)
        end

        should "not remove bad_link tag for recognized but unhandled sources" do
          @post.update!(tag_string: "bad_link tag1 tag2", source: "https://i.etsystatic.com/isbl/ef769d/65460303/isbl_3360x840.65460303_idqpnurw.jpg")
          assert_equal("bad_link tag1 tag2", @post.tag_string)
        end

        should "remove the bad_link tag when using the source: metatag" do
          @post.update!(tag_string: "aaa source:https://pbs.twimg.com/media/FQjQA1mVgAMcHLv.jpg:orig")
          assert_equal("aaa bad_link", @post.tag_string)

          @post.update!(tag_string: "aaa source:https://i.pximg.net/img-original/img/2022/04/25/08/03/14/97867015_p0.png")
          assert_equal("aaa", @post.tag_string)
        end
      end

      context "a post with a bad source" do
        should "add the bad_source tag for known bad sources" do
          @post.update!(source: "https://twitter.com/danboorubot/")
          assert_equal("bad_source tag1 tag2", @post.tag_string)

          @post.update!(source: "https://www.pixiv.net/en/users/6210796")
          assert_equal("bad_source tag1 tag2", @post.tag_string)
        end

        should "remove the bad_source tag for known good sources" do
          @post.update!(tag_string: "bad_source tag1 tag2")
          @post.update!(source: "https://twitter.com/kafun/status/1520766650907521024")
          assert_equal("tag1 tag2", @post.tag_string)
        end

        should "not add the bad_source tag for unknown sources" do
          @post.update!(source: "https://www.example.com/image.html")
          assert_equal("tag1 tag2", @post.tag_string)
        end

        should "not remove the bad_source tag for unknown sources" do
          @post.update!(tag_string: "bad_source tag1 tag2", source: "https://www.example.com/image.html")
          assert_equal("bad_source tag1 tag2", @post.tag_string)
        end

        should "not add the bad_source tag for recognized but unhandled sources" do
          @post.update!(tag_string: "tag1 tag2", source: "https://www.etsy.com/shop/yeurei")
          assert_equal("tag1 tag2", @post.tag_string)
        end

        should "not remove the bad_source tag for recognized but unhandled sources" do
          @post.update!(tag_string: "bad_source tag1 tag2", source: "https://www.etsy.com/shop/yeurei")
          assert_equal("bad_source tag1 tag2", @post.tag_string)
        end

        should "remove the bad_source tag when using the source: metatag" do
          @post.update!(tag_string: "aaa source:https://twitter.com/danboorubot/")
          assert_equal("aaa bad_source", @post.tag_string)

          @post.update!(tag_string: "aaa source:https://twitter.com/kafun/status/1520766650907521024")
          assert_equal("aaa", @post.tag_string)
        end
      end

      context "a post with a blank source" do
        should "remove the non-web_source tag" do
          @post.update!(source: "", tag_string: "non-web_source")
          @post.save!
          assert_equal("tagme", @post.tag_string)
        end
      end

      context "a post with a https:// source" do
        should "remove the non-web_source tag" do
          @post.update!(source: "https://www.example.com", tag_string: "non-web_source")
          @post.save!
          assert_equal("tagme", @post.tag_string)
        end
      end

      should "have an array representation of its tags" do
        post = create(:post)
        post.reload
        post.tag_string = "aaa bbb"
        assert_equal(%w[aaa bbb], post.tag_array)
        assert_equal(%w[tag1 tag2], post.tag_array_was)
      end

      context "with large dimensions" do
        setup do
          @post.image_width = 10_000
          @post.image_height = 10
          @post.tag_string = ""
          @post.save
        end

        should "have the appropriate dimension tags added automatically" do
          assert_match(/incredibly_absurdres/, @post.tag_string)
          assert_match(/absurdres/, @post.tag_string)
          assert_match(/highres/, @post.tag_string)
        end
      end

      should "add the wide_image and tall_image tags automatically" do
        @post.update!(image_width: 4096, image_height: 1024, tag_string: "")
        assert_equal(%w[absurdres highres tagme wide_image], @post.tag_array.sort)

        @post.update!(image_width: 1024, image_height: 4096, tag_string: "")
        assert_equal(%w[absurdres highres tagme tall_image], @post.tag_array.sort)

        @post.update!(image_width: 1024, image_height: 4095, tag_string: "")
        assert_equal(%w[absurdres highres tagme], @post.tag_array.sort)
      end

      should "add the absurdres and highres tags based on either dimension" do
        @post.update!(image_width: 3200, image_height: 1000, tag_string: "aaa")
        assert_equal(%w[aaa absurdres highres], @post.tag_array.sort)

        @post.update!(image_width: 1000, image_height: 2400, tag_string: "aaa")
        assert_equal(%w[aaa absurdres highres], @post.tag_array.sort)

        @post.update!(image_width: 1600, image_height: 1000, tag_string: "aaa")
        assert_equal(%w[aaa highres], @post.tag_array.sort)

        @post.update!(image_width: 1000, image_height: 1200, tag_string: "aaa")
        assert_equal(%w[aaa highres], @post.tag_array.sort)

        @post.update!(image_width: 1599, image_height: 1199, tag_string: "aaa")
        assert_equal(%w[aaa], @post.tag_array.sort)
      end

      should "only add the lowres tag when both dimensions are 500 pixels or less" do
        @post.update!(image_width: 500, image_height: 500, tag_string: "aaa")
        assert_equal(%w[aaa lowres], @post.tag_array.sort)

        @post.update!(image_width: 500, image_height: 501, tag_string: "aaa")
        assert_equal(%w[aaa], @post.tag_array.sort)
      end

      should "remove the tagme tag from posts with 30 or more tags" do
        @post.update!(tag_string: "tagme #{(1..28).map { |n| "tag#{n}" }.join(" ")}")
        assert_includes(@post.tag_array, "tagme")

        @post.update!(tag_string: "tagme #{(1..29).map { |n| "tag#{n}" }.join(" ")}")
        assert_not_includes(@post.tag_array, "tagme")
      end

      should "add the meme tag automatically to posts with a _(meme) tag" do
        @post.update!(tag_string: "distracted_boyfriend_(meme)")

        assert_includes(@post.tag_array, "meme")
      end

      context "with a .zip file extension" do
        setup do
          @post.file_ext = "zip"
          @post.tag_string = ""
          @post.save
        end

        should "have the appropriate file type tag added automatically" do
          assert_match(/ugoira/, @post.tag_string)
        end
      end

      context "with a .webm file extension" do
        setup do
          create(:tag_implication, antecedent_name: "video", consequent_name: "animated")
          @post.file_ext = "webm"
          @post.tag_string = ""
          @post.save
        end

        should "have the appropriate file type tag added automatically" do
          assert_match(/video/, @post.tag_string)
        end

        should "apply implications after adding the file type tag" do
          assert(@post.has_tag?("animated"), "expected 'video' to imply 'animated'")
        end
      end

      context "with a .swf file extension" do
        setup do
          @post.file_ext = "swf"
          @post.tag_string = ""
          @post.save
        end

        should "have the appropriate file type tag added automatically" do
          assert_match(/flash/, @post.tag_string)
        end
      end

      context "with *_(cosplay) tags" do
        should "add the character tags and the cosplay tag" do
          @post.add_tag("hakurei_reimu_(cosplay)")
          @post.add_tag("hatsune_miku_(cosplay)")
          @post.save

          assert(@post.has_tag?("hakurei_reimu"))
          assert(@post.has_tag?("hatsune_miku"))
          assert(@post.has_tag?("cosplay"))
        end

        should "not add the _(cosplay) tag if it conflicts with an existing tag" do
          create(:tag, name: "little_red_riding_hood", category: Tag.categories.copyright)
          @post = create(:post, tag_string: "little_red_riding_hood_(cosplay)")

          assert_equal(false, @post.has_tag?("little_red_riding_hood"))
          assert_equal(false, @post.has_tag?("cosplay"))
          assert_equal(true, @post.warnings[:base].grep(/Couldn't add tag/).present?)
          assert_match(/'little_red_riding_hood_\(cosplay\)' is not allowed because 'little_red_riding_hood' is not a character tag/, @post.warnings.full_messages.join)
        end

        should "not add the _(cosplay) tag if the character tag is deprecated" do
          create(:tag, name: "hijiri_byakuren", category: Tag.categories.character, is_deprecated: true)
          @post = create(:post, tag_string: "hijiri_byakuren_(cosplay)")

          assert_equal(false, @post.has_tag?("hijiri_byakuren_(cosplay)"))
          assert_equal(false, @post.has_tag?("hijiri_byakuren"))
          assert_equal(false, @post.has_tag?("cosplay"))
          assert_equal(true, @post.warnings[:base].grep(/Couldn't add tag/).present?)
          assert_match(/'hijiri_byakuren_\(cosplay\)' is not allowed because 'hijiri_byakuren' is deprecated/, @post.warnings.full_messages.join)
        end

        should "allow creating a _(cosplay) tag for an empty general tag" do
          @tag = create(:tag, name: "hatsune_miku", post_count: 0, category: Tag.categories.general)
          @post = create(:post, tag_string: "hatsune_miku_(cosplay)")

          assert_equal("cosplay hatsune_miku hatsune_miku_(cosplay)", @post.reload.tag_string)
          assert_equal(true, @tag.reload.character?)
        end
      end

      context "that has been updated" do
        should "create a new version if it's the first version" do
          assert_difference("PostVersion.count", 1) do
            post = create(:post, tag_string: "foo")

            assert_equal("foo", post.versions.last.tags)
            assert_equal(["foo"], post.versions.last.added_tags)
          end
        end

        should "create a new version if it's been over an hour since the last update" do
          post = create(:post, tag_string: "foo")

          travel(6.hours) do
            assert_difference("PostVersion.count", 1) do
              post.update(tag_string: "bar foo")
            end
          end

          assert_equal("bar foo", post.versions.last.tags)
          assert_equal(["bar"], post.versions.last.added_tags)
        end

        should "merge with the previous version if the updater is the same user and it's been less than an hour" do
          post = create(:post, tag_string: "foo")

          assert_difference("PostVersion.count", 0) do
            post.update(tag_string: "foo bar")
          end

          assert_equal("bar foo", post.versions.last.tags)
          # assert_equal(%w[bar foo], post.versions.last.added_tags)
        end

        should "create a new version even if adding a metatag fails" do
          travel(2.hours) do
            @post.update!(tag_string: "foo status:banned")
          end

          assert_equal(false, @post.reload.is_banned?)
          assert_equal(2, @post.versions.last.version)
          assert_equal("foo", @post.tag_string)
          assert_equal("foo", @post.versions.last.tags)
        end

        should "record the changes correctly when using a metatag that modifies the post itself" do
          travel(2.hours) do
            @post.update!(tag_string: "foo fav:me")
          end

          assert_equal(1, @post.reload.score)
          assert_equal(2, @post.versions.last.version)
          assert_equal("foo", @post.tag_string)
          assert_equal("foo", @post.versions.last.tags)
        end

        should "increment the updater's post_update_count" do
          post = create(:post, tag_string: "aaa bbb ccc")
          travel(2.hours)

          # XXX in the test environment the update count gets bumped twice: and
          # once by Post#post_update_count, and once by the counter cache. in
          # production the counter cache doesn't bump the count, because
          # versions are created on a separate server.
          assert_difference("CurrentUser.user.reload.post_update_count", 2) do
            post.update(tag_string: "zzz")
          end
        end

        should "reset its tag array cache" do
          post = create(:post, tag_string: "aaa bbb ccc")
          user = create(:user)
          assert_equal(%w[aaa bbb ccc], post.tag_array)
          post.tag_string = "ddd eee fff"
          post.tag_string = "ddd eee fff"
          post.save
          assert_equal("ddd eee fff", post.tag_string)
          assert_equal(%w[ddd eee fff], post.tag_array)
        end

        should "create the actual tag records" do
          assert_difference("Tag.count", 3) do
            create(:post, tag_string: "aaa bbb ccc")
          end
        end

        should "update the post counts of relevant tag records" do
          post1 = create(:post, tag_string: "aaa bbb ccc")
          post2 = create(:post, tag_string: "bbb ccc ddd")
          post3 = create(:post, tag_string: "ccc ddd eee")
          assert_equal(1, Tag.find_by_name("aaa").post_count)
          assert_equal(2, Tag.find_by_name("bbb").post_count)
          assert_equal(3, Tag.find_by_name("ccc").post_count)
          post3.reload
          post3.tag_string = "xxx"
          post3.save
          assert_equal(1, Tag.find_by_name("aaa").post_count)
          assert_equal(2, Tag.find_by_name("bbb").post_count)
          assert_equal(2, Tag.find_by_name("ccc").post_count)
          assert_equal(1, Tag.find_by_name("ddd").post_count)
          assert_equal(0, Tag.find_by_name("eee").post_count)
          assert_equal(1, Tag.find_by_name("xxx").post_count)
        end

        should "update its tag counts" do
          artist_tag = create(:artist_tag)
          copyright_tag = create(:copyright_tag)
          general_tag = create(:tag)
          new_post = create(:post, tag_string: "#{artist_tag.name} #{copyright_tag.name} #{general_tag.name}")
          assert_equal(1, new_post.tag_count_artist)
          assert_equal(1, new_post.tag_count_copyright)
          assert_equal(1, new_post.tag_count_general)
          assert_equal(0, new_post.tag_count_character)
          assert_equal(3, new_post.tag_count)

          new_post.tag_string = "babs"
          new_post.save
          assert_equal(0, new_post.tag_count_artist)
          assert_equal(0, new_post.tag_count_copyright)
          assert_equal(1, new_post.tag_count_general)
          assert_equal(0, new_post.tag_count_character)
          assert_equal(1, new_post.tag_count)
        end

        should "merge any tag changes that were made after loading the initial set of tags part 1" do
          post = create(:post, tag_string: "aaa bbb ccc")

          # user a adds <ddd>
          post_edited_by_user_a = Post.find(post.id)
          post_edited_by_user_a.old_tag_string = "aaa bbb ccc"
          post_edited_by_user_a.tag_string = "aaa bbb ccc ddd"
          post_edited_by_user_a.save

          # user b removes <ccc> adds <eee>
          post_edited_by_user_b = Post.find(post.id)
          post_edited_by_user_b.old_tag_string = "aaa bbb ccc"
          post_edited_by_user_b.tag_string = "aaa bbb eee"
          post_edited_by_user_b.save

          # final should be <aaa>, <bbb>, <ddd>, <eee>
          final_post = Post.find(post.id)
          assert_equal("aaa bbb ddd eee", final_post.tag_string)
        end

        should "merge any tag changes that were made after loading the initial set of tags part 2" do
          # This is the same as part 1, only the order of operations is reversed.
          # The results should be the same.

          post = create(:post, tag_string: "aaa bbb ccc")

          # user a removes <ccc> adds <eee>
          post_edited_by_user_a = Post.find(post.id)
          post_edited_by_user_a.old_tag_string = "aaa bbb ccc"
          post_edited_by_user_a.tag_string = "aaa bbb eee"
          post_edited_by_user_a.save

          # user b adds <ddd>
          post_edited_by_user_b = Post.find(post.id)
          post_edited_by_user_b.old_tag_string = "aaa bbb ccc"
          post_edited_by_user_b.tag_string = "aaa bbb ccc ddd"
          post_edited_by_user_b.save

          # final should be <aaa>, <bbb>, <ddd>, <eee>
          final_post = Post.find(post.id)
          assert_equal("aaa bbb ddd eee", final_post.tag_string)
        end

        should "merge any parent, source, and rating changes that were made after loading the initial set" do
          post = create(:post, parent: nil, source: "", rating: "q")
          parent_post = create(:post)

          # user a changes rating to safe, adds parent
          post_edited_by_user_a = Post.find(post.id)
          post_edited_by_user_a.old_parent_id = ""
          post_edited_by_user_a.old_source = ""
          post_edited_by_user_a.old_rating = "q"
          post_edited_by_user_a.parent_id = parent_post.id
          post_edited_by_user_a.source = nil
          post_edited_by_user_a.rating = "s"
          post_edited_by_user_a.save

          # user b adds source
          post_edited_by_user_b = Post.find(post.id)
          post_edited_by_user_b.old_parent_id = ""
          post_edited_by_user_b.old_source = ""
          post_edited_by_user_b.old_rating = "q"
          post_edited_by_user_b.parent_id = nil
          post_edited_by_user_b.source = "http://example.com"
          post_edited_by_user_b.rating = "q"
          post_edited_by_user_b.save

          # final post should be rated safe and have the set parent and source
          final_post = Post.find(post.id)
          assert_equal(parent_post.id, final_post.parent_id)
          assert_equal("http://example.com", final_post.source)
          assert_equal("s", final_post.rating)
        end
      end

      context "that has been tagged with a metatag" do
        should "not include the metatag in its tag string" do
          post = create(:post)
          post.tag_string = "aaa pool:1234 pool:test rating:s fav:bob"
          post.save
          assert_equal("aaa", post.tag_string)
        end
      end

      context "with a source" do
        should normalize_attribute(:source).from("pokémon".unicode_normalize(:nfd)).to("pokémon".unicode_normalize(:nfc))
        should normalize_attribute(:source).from(nil).to("")

        context "that is not from pixiv" do
          should "clear the pixiv id" do
            @post.pixiv_id = 1234
            @post.update(source: "http://fc06.deviantart.net/fs71/f/2013/295/d/7/you_are_already_dead__by_mar11co-d6rgm0e.jpg")
            assert_nil(@post.pixiv_id)

            @post.pixiv_id = 1234
            @post.update(source: "http://pictures.hentai-foundry.com//a/AnimeFlux/219123.jpg")
            assert_nil(@post.pixiv_id)
          end
        end

        context "that is from pixiv" do
          should "save the pixiv id" do
            @post.update(source: "http://i1.pixiv.net/img-original/img/2014/10/02/13/51/23/46304396_p0.png")
            assert_equal(46_304_396, @post.pixiv_id)
            @post.pixiv_id = nil
          end
        end

        context "like 'Blog.'" do
          should "not raise an exception" do
            @post.update!(source: "Blog.")
            assert_equal("Blog.", @post.source)
          end
        end

        context "that is an IP address" do
          should "not raise an exception" do
            @post.update!(source: "http://127.0.0.1/image.jpg")
            assert_equal("http://127.0.0.1/image.jpg", @post.source)
          end
        end
      end

      context "when validating tags" do
        should "warn when creating a new general tag" do
          @post.add_tag("tag")
          @post.save

          assert_match(/Created 1 new tag: \[\[tag\]\]/, @post.warnings.full_messages.join)
        end

        should "warn when adding an artist tag without an artist entry" do
          @post.add_tag("artist:bkub")
          @post.save

          assert_match(/Artist \[\[bkub\]\] requires an artist entry./, @post.warnings.full_messages.join)
        end

        should "warn when a tag removal failed due to implications or automatic tags" do
          create(:tag_implication, antecedent_name: "cat", consequent_name: "animal")
          @post.reload
          @post.update(old_tag_string: @post.tag_string, tag_string: "chen_(cosplay) char:chen cosplay cat animal")
          @post.warnings.clear
          @post.reload
          @post.update(old_tag_string: @post.tag_string, tag_string: "chen_(cosplay) chen cosplay cat -cosplay")

          assert_match(/\[\[animal\]\] and \[\[cosplay\]\] could not be removed./, @post.warnings.full_messages.join)
        end

        should "warn when a post from a known source is missing an artist tag" do
          post = build(:post, source: "https://www.pixiv.net/member_illust.php?mode=medium&illust_id=65985331")
          post.save
          assert_match(/Artist tag is required. Edit the post to add one/, post.warnings.full_messages.join)
        end

        should "warn when missing a copyright tag" do
          assert_match(/Copyright tag is required/, @post.warnings.full_messages.join)
        end

        should "warn when an upload doesn't have enough tags" do
          post = create(:post, tag_string: "tagme")
          assert_match(/Uploads must have at least \d+ general tags/, post.warnings.full_messages.join)
        end

        should "not warn when an upload has 10 general tags" do
          post = create(:post, tag_string: (1..10).map { |n| "tag_#{n}" }.join(" "))
          assert_no_match(/Uploads must have at least/, post.warnings.full_messages.join)
        end
      end
    end
  end

  context "Updating:" do
    context "an existing post" do
      setup { @post = create(:post) }

      should "only change the post counts of tags that were added or removed" do
        @post.reload.update!(tag_string: "tag1 abc")

        assert_equal(1, Tag.find_by_name("tag1").post_count)
        assert_equal(0, Tag.find_by_name("tag2").post_count)
        assert_equal(1, Tag.find_by_name("abc").post_count)
      end
    end

    context "when the number of new tags created per minute is limited" do
      setup do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        @post = create(:post, tag_string: "tag1")
      end

      should "not allow a member to create too many new tags" do
        stub_const(Post, :MAX_NEW_TAGS, 2) do
          as(create(:user)) { @post.update(tag_string: "tag1 new1 new2 new3") }
        end

        assert_equal(["You can't create more than 2 new tags per 1 minute. Wait a while and try again"], @post.errors[:base])
        assert_equal("tag1", @post.reload.tag_string)
        assert_not(Tag.exists?(name: "new1"))
      end

      should "not count tags that already exist" do
        create(:tag, name: "tag2")

        stub_const(Post, :MAX_NEW_TAGS, 2) do
          as(create(:user)) { @post.update!(tag_string: "tag1 tag2 new1 new2") }
        end

        assert_equal("new1 new2 tag1 tag2", @post.reload.tag_string)
      end

      should "not limit builders" do
        stub_const(Post, :MAX_NEW_TAGS, 2) do
          as(create(:builder_user)) { @post.update!(tag_string: "tag1 new1 new2 new3") }
        end

        assert_equal("new1 new2 new3 tag1", @post.reload.tag_string)
      end
    end

    context "when the number of tags changed per minute is limited" do
      setup do
        Danbooru.config.stubs(:rate_limits_enabled?).returns(true)
        @post = create(:post, tag_string: "tag1")
        %w[tag2 tag3 tag4].each { |name| create(:tag, name: name) }
      end

      should "not allow a member to change too many tags on another user's post" do
        stub_const(Post, :MAX_CHANGED_TAGS, 2) do
          as(create(:user)) { @post.update(tag_string: "tag1 tag2 tag3 tag4") }
        end

        assert_equal(["You can't add or remove more than 2 tags per 1 minute. Wait a while and try again"], @post.errors[:base])
        assert_equal("tag1", @post.reload.tag_string)
      end

      should "not limit the uploader" do
        stub_const(Post, :MAX_CHANGED_TAGS, 2) do
          as(@post.uploader) { @post.update!(tag_string: "tag1 tag2 tag3 tag4") }
        end

        assert_equal("tag1 tag2 tag3 tag4", @post.reload.tag_string)
      end

      should "not limit builders" do
        stub_const(Post, :MAX_CHANGED_TAGS, 2) do
          as(create(:builder_user)) { @post.update!(tag_string: "tag1 tag2 tag3 tag4") }
        end

        assert_equal("tag1 tag2 tag3 tag4", @post.reload.tag_string)
      end
    end

    context "A post" do
      setup { @post = create(:post) }
      subject { @post }

      should "not allow values S, safe, derp" do
        ["S", "safe", "derp"].each do |rating|
          subject.rating = rating
          assert(subject.invalid?)
        end
      end

      should "allow values g, s, q, e" do
        ["g", "s", "q", "e"].each do |rating|
          subject.rating = rating
          assert(subject.valid?)
        end
      end
    end
  end

  context "Favorites:" do
    context "Removing a post from a user's favorites" do
      setup do
        @user = create(:contributor_user)
        @post = create(:post)
        create(:favorite, post: @post, user: @user)
        @user.reload
      end

      should "decrement the user's favorite_count" do
        assert_difference("@user.reload.favorite_count", -1) do
          Favorite.destroy_by(post: @post, user: @user)
        end
      end

      should "decrement the post's score for gold users" do
        assert_difference("@post.reload.score", -1) do
          Favorite.destroy_by(post: @post, user: @user)
        end
      end

      should "decrement the post's score for basic users" do
        @member = create(:user)

        assert_difference("@post.reload.score", -1) do
          Favorite.destroy_by(post: @post, user: @user)
        end
      end

      should "not decrement the user's favorite_count if the user did not favorite the post" do
        @post2 = create(:post)
        assert_no_difference("@user.favorite_count") do
          Favorite.destroy_by(post: @post2, user: @user)
        end
      end
    end

    context "Adding a post to a user's favorites" do
      setup do
        @user = create(:contributor_user)
        @post = create(:post)
      end

      should "increment the user's favorite_count" do
        assert_difference("@user.favorite_count", 1) do
          create(:favorite, post: @post, user: @user)
        end
      end

      should "increment the post's score for gold users" do
        create(:favorite, post: @post, user: @user)
        assert_equal(1, @post.reload.score)
      end

      should "not increment the post's score for basic users" do
        @member = create(:user)
        create(:favorite, post: @post, user: @member)
        assert_equal(0, @post.score)
      end
    end

    context "Moving favorites to a parent post" do
      setup do
        @parent = create(:post)
        @child = create(:post, parent: @parent)

        @user1 = create(:user, enable_private_favorites: true)
        @gold1 = create(:gold_user)

        create(:favorite, post: @child, user: @user1)
        create(:favorite, post: @child, user: @gold1)

        @child.give_favorites_to_parent
        @child.reload
        @parent.reload
      end

      should "move the favorites" do
        assert_equal(0, @child.fav_count)
        assert_equal(0, @child.favorites.count)
        assert_equal([], @child.favorites.pluck(:user_id))

        assert_equal(2, @parent.fav_count)
        assert_equal(2, @parent.favorites.count)
        assert_equal([@user1.id, @gold1.id], @parent.favorites.pluck(:user_id))
      end

      should "do nothing for posts without a parent" do
        @parent.give_favorites_to_parent

        assert_equal(2, @parent.reload.fav_count)
        assert_equal(1, ModAction.where(category: "post_move_favorites").count)
      end

      should "create a vote for each user who can vote" do
        assert(@parent.votes.exists?(user: @gold1))
        assert(@parent.votes.exists?(user: @user1))
        assert_equal(2, @parent.score)
      end
    end
  end

  context "PostPolicy#update?" do
    should "check whether the policy's user can see the post, not the current user" do
      post = create(:post, is_banned: true)

      assert_equal(true, PostPolicy.new(create(:approver), post).update?)
      assert_equal(false, PostPolicy.new(create(:user), post).update?)
    end
  end

  context "Uploading:" do
    context "Uploading a post" do
      should "capture who uploaded the post" do
        post = create(:post)
        user1 = create(:user)
        user2 = create(:user)
        user3 = create(:user)

        post.uploader = user1
        assert_equal(user1.id, post.uploader_id)

        post.uploader_id = user2.id
        assert_equal(user2.id, post.uploader_id)
        assert_equal(user2.id, post.uploader_id)
        assert_equal(user2.name, post.uploader.name)
      end

      should "increment the uploaders post_upload_count" do
        assert_difference(-> { CurrentUser.user.post_upload_count }) do
          create(:post, uploader: CurrentUser.user)
          CurrentUser.user.reload
        end
      end
    end

    context "Uploading a file that isn't available" do
      should "be invalid if the file failed to upload or has been deleted" do
        failed_post = Post.new(uploader: create(:user), md5: create(:media_asset, status: "failed").md5, rating: "q", tag_string: "tagme")
        deleted_post = Post.new(uploader: create(:user), md5: create(:media_asset, status: "deleted").md5, rating: "q", tag_string: "tagme")

        assert_equal(false, failed_post.valid?)
        assert_equal(["The file isn't available. It may have failed to upload or been deleted. Try uploading it again"], failed_post.errors[:base])
        assert_equal(false, deleted_post.valid?)
        assert_equal(["The file isn't available. It may have failed to upload or been deleted. Try uploading it again"], deleted_post.errors[:base])
      end
    end
  end

  context "Voting:" do
    should "allow members to vote" do
      user = create(:user)
      post = create(:post)

      assert_nothing_raised { post.vote!(1, user) }
      assert_equal(1, post.votes.count)
      assert_equal(1, post.reload.score)
    end

    should "ignore votes by users who can't vote" do
      user = create(:user)
      post = create(:post)
      post.vote!(1, user)
      user.update!(is_banned: true)

      post.vote!(-1, user)
      post.unvote!(1, user)

      assert_equal(1, post.reload.score)
    end

    should "not allow duplicate votes" do
      user = create(:gold_user)
      post = create(:post)

      post.vote!(1, user)
      post.vote!(1, user)

      assert_equal(1, post.reload.score)
      assert_equal(1, post.votes.active.count)
    end

    should "allow undoing of votes" do
      user = create(:gold_user)
      post = create(:post)

      # We deliberately don't call post.reload until the end to verify that
      # post.unvote! returns the correct score even when not forcibly reloaded.
      post.vote!(1, user)
      assert_equal(1, post.score)
      assert_equal(1, post.up_score)
      assert_equal(0, post.down_score)
      assert_equal(1, post.votes.active.positive.count)

      post.votes.last.soft_delete!
      post.reload
      assert_equal(0, post.score)
      assert_equal(0, post.up_score)
      assert_equal(0, post.down_score)
      assert_equal(0, post.votes.active.count)

      post.vote!(-1, user)
      assert_equal(-1, post.score)
      assert_equal(0, post.up_score)
      assert_equal(-1, post.down_score)
      assert_equal(1, post.votes.active.negative.count)

      post.votes.last.soft_delete!
      post.reload
      assert_equal(0, post.score)
      assert_equal(0, post.up_score)
      assert_equal(0, post.down_score)
      assert_equal(0, post.votes.active.count)

      post.vote!(1, user)
      assert_equal(1, post.score)
      assert_equal(1, post.up_score)
      assert_equal(0, post.down_score)
      assert_equal(1, post.votes.active.positive.count)

      post.reload
      assert_equal(1, post.score)
    end
  end

  context "Copying notes:" do
    should_when_fixed "leave a deleted note saying where the notes were copied from (#7358)" do
      post = create(:post)
      other_post = create(:post)
      create(:note, post: post, body: "one")
      create(:note, post: post, body: "two")
      create(:note, post: post, body: "deleted", is_active: false)
      post.reload.copy_notes_to(other_post)

      assert_equal(["one", "two"], other_post.notes.active.map(&:body).sort)
      assert_equal(["Copied 2 notes from post ##{post.id}."], other_post.notes.where(is_active: false).map(&:body))
    end
  end

  context "Reverting: " do
    context "a post that has been updated" do
      setup do
        @post = create(:post, rating: "q", tag_string: "aaa", source: "")
        travel(2.hours)
        @post.reload
        @post.update(tag_string: "aaa bbb ccc ddd")
        travel(2.hours)
        @post.reload
        @post.update(tag_string: "bbb xxx yyy", source: "http://xyz.com")
        travel(2.hours)
        @post.reload
        @post.update(tag_string: "bbb mmm yyy", source: "http://abc.com")
        @post.reload
      end

      context "and then reverted to an early version" do
        setup do
          @post.revert_to(@post.versions[1], attributes: %i[tag_string rating source parent_id])
        end

        should "correctly revert all fields" do
          assert_equal("aaa bbb ccc ddd", @post.tag_string)
          assert_equal("", @post.source)
          assert_equal("q", @post.rating)
        end
      end

      context "and then reverted with only some attributes allowed" do
        setup do
          @post.revert_to(@post.versions[1], attributes: %i[tag_string])
        end

        should "only revert the allowed attributes" do
          assert_equal("aaa bbb ccc ddd", @post.tag_string)
          assert_equal("http://abc.com", @post.source)
        end
      end

      context "and then reverted to a later version" do
        setup do
          @post.revert_to(@post.versions[-2], attributes: %i[tag_string rating source parent_id])
        end

        should "correctly revert all fields" do
          assert_equal("bbb xxx yyy", @post.tag_string)
          assert_equal("http://xyz.com", @post.source)
          assert_equal("q", @post.rating)
        end
      end
    end
  end

  context "URLs:" do
    should "generate the correct urls for animated gifs" do
      @post = create(:post_with_file, filename: "gif/test-animated-86x52.gif")

      assert_equal("https://www.example.com/data/180x180/77/d8/77d89bda37ea3af09158ed3282f8334f.jpg", @post.preview_file_url)
      assert_equal("https://www.example.com/data/original/77/d8/77d89bda37ea3af09158ed3282f8334f.gif", @post.large_file_url)
      assert_equal("https://www.example.com/data/original/77/d8/77d89bda37ea3af09158ed3282f8334f.gif", @post.file_url)
    end

    should "use the given user in file_url_for, not the current user" do
      @post = create(:post_with_file, tag_string: "touhou")
      CurrentUser.user = nil

      assert_equal(@post.file_url, @post.file_url_for(build(:user)))
    end

    should "use a placeholder thumbnail for Flash files" do
      post = build(:post, file_ext: "swf", media_asset: build(:media_asset, file_ext: "swf"))

      assert_match(%r{/images/flash-preview\.png\z}, post.preview_file_url)
    end
  end

  context "Image sizes:" do
    should "make the sample of a very wide image at least 1 pixel tall" do
      post = build(:post, image_width: 16_000, image_height: 10)

      assert_equal(850, post.large_image_width)
      assert_equal(1, post.large_image_height)
    end

    should "depend on the user's default image size" do
      post = build(:post, image_width: 1700, image_height: 1000)
      large_user = build(:user, default_image_size: "large")
      original_user = build(:user, default_image_size: "original")

      assert_equal([850, 500], [post.image_width_for(large_user), post.image_height_for(large_user)])
      assert_equal([1700, 1000], [post.image_width_for(original_user), post.image_height_for(original_user)])
    end

    should "have a sample only for large static images and ugoiras" do
      assert_equal(true, build(:post, image_width: 1700, file_ext: "jpg").has_large?)
      assert_equal(false, build(:post, image_width: 850, file_ext: "jpg").has_large?)
      assert_equal(false, build(:post, image_width: 1700, file_ext: "gif", tag_string: "animated_gif").has_large?)
      assert_equal(false, build(:post, image_width: 1700, file_ext: "mp4").has_large?)
      assert_equal(true, build(:post, image_width: 300, file_ext: "zip").has_large?)
    end
  end

  context "Searching:" do
    context "the user_tag_match method" do
      should "not negate conditions before the search" do
        @post1 = create(:pending_post, tag_string: "solo")
        @post2 = create(:deleted_post, tag_string: "touhou")

        assert_equal([@post1.id], Post.pending.anon_tag_match("solo").pluck(:id))
        assert_equal([], Post.pending.anon_tag_match("-solo").pluck(:id))
        assert_equal([@post2.id], Post.deleted.anon_tag_match("touhou").pluck(:id))
        assert_equal([], Post.deleted.anon_tag_match("-touhou").pluck(:id))
      end
    end

    should "find posts a user has reacted to with the reacted: metatag" do
      user = create(:user)
      post1 = create(:post)
      post2 = create(:post)
      # Reactions are disabled by default, so skip the reaction_id validation.
      Reaction.new(creator: user, model: post1, reaction_id: "like").save!(validate: false)
      Reaction.new(creator: create(:user), model: post2, reaction_id: "like").save!(validate: false)

      assert_equal([post1], Post.anon_tag_match("reacted:#{user.name}"))
      assert_equal([], Post.anon_tag_match("reacted:nobody"))
    end

    should "sort by the order param" do
      post1 = create(:post, score: 1)
      post2 = create(:post, score: 3)
      post3 = create(:post, score: 2)

      assert_search_equals([post2, post3, post1], order: "score")
      assert_search_equals([post3, post2, post1])
    end
  end
end
