require "test_helper"

class TagAliasTest < ActiveSupport::TestCase
  context "A tag alias" do
    setup do
      @admin = create(:admin_user)

      travel_to(1.month.ago) do
        user = create(:user)
        CurrentUser.user = user
      end
    end

    teardown do
      CurrentUser.user = nil
    end

    should "not allow unknown statuses" do
      assert_raises(ArgumentError) { build(:tag_alias).status = "bogus" }
    end

    context "searching by status" do
      should "work for a list of statuses" do
        @active = create(:tag_alias, status: "active")
        @deleted = create(:tag_alias, status: "deleted")

        assert_equal([@deleted.id, @active.id], TagAlias.search({ status: ["Active", "deleted"] }, User.anonymous).ids)
        assert_equal([@deleted.id, @active.id], TagAlias.search({ status: "active,deleted" }, User.anonymous).ids)
        assert_equal([@active.id], TagAlias.search({ status: ["", "active"] }, User.anonymous).ids)
        assert_raises(Searchable::SearchError) { TagAlias.search({ status: { x: "1" }}, User.anonymous).load }
      end
    end

    context "on validation" do
      subject do
        create(:tag, name: "aaa")
        create(:tag, name: "bbb")
        create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb", status: "active")
      end

      should normalize_attribute(:antecedent_name).from(" FOO BAR ").to("foo_bar")
      should normalize_attribute(:consequent_name).from(" FOO BAR ").to("foo_bar")

      should define_enum_for(:status).backed_by_column_of_type(:string).with_default(:active)
      should allow_value("active").for(:status)
      should allow_value("deleted").for(:status)

      should allow_value(nil).for(:forum_topic_id)
      should_not allow_value(-1).for(:forum_topic_id).with_message("must exist", against: :forum_topic)

      should allow_value(nil).for(:approver_id)
      should_not allow_value(-1).for(:approver_id).with_message("must exist", against: :approver)

      # should_not allow_value(nil).for(:creator_id) # XXX https://github.com/thoughtbot/shoulda-context/issues/53
      should_not allow_value(-1).for(:creator_id).with_message("must exist", against: :creator)

      should "not allow duplicate active aliases" do
        ta1 = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb", status: "active")
        ta2 = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb", status: "retired")
        ta3 = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb", status: "deleted")
        ta4 = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb", status: "deleted")
        [ta1, ta2, ta3, ta4].each { |ta| assert(ta.valid?) }

        ta4.update(status: "active")
        assert_includes(ta4.errors[:antecedent_name], "has already been taken")
      end
    end

    context "#reject!" do
      should "not be blocked by validations" do
        ta1 = create(:tag_alias, antecedent_name: "kitty", consequent_name: "kitten", status: "active")
        ta2 = build(:tag_alias, antecedent_name: "cat", consequent_name: "kitty", status: "active")

        ta2.reject!
        assert_equal("deleted", ta2.reload.status)
      end
    end

    should "populate the creator information" do
      ta = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb", creator: CurrentUser.user)
      assert_equal(CurrentUser.user.id, ta.creator_id)
    end

    should "convert a tag to its normalized version" do
      tag1 = create(:tag, name: "aaa")
      tag2 = create(:tag, name: "bbb")
      ta = create(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb")

      assert_equal(["bbb"], TagAlias.to_aliased("aaa"))
      assert_equal(["bbb", "ccc"], TagAlias.to_aliased(["aaa", "ccc"]))
      assert_equal(["ccc", "bbb"], TagAlias.to_aliased(["ccc", "bbb"]))
      assert_equal(["bbb", "bbb"], TagAlias.to_aliased(["aaa", "aaa"]))
    end

    should "handle abbreviations in TagAlias.to_aliased" do
      create(:tag, name: "hair_ribbon", post_count: 300_000)
      create(:tag, name: "hakurei_reimu", post_count: 50_000)
      create(:tag, name: "kirisama_marisa", post_count: 50_000)
      create(:tag, name: "kaname_madoka", post_count: 20_000)

      assert_equal(["hair_ribbon"], TagAlias.to_aliased(["/hr"]))
      assert_equal(["kirisama_marisa"], TagAlias.to_aliased(["/km"]))
      assert_equal(["hair_ribbon", "kirisama_marisa"], TagAlias.to_aliased(["/hr", "/km"]))
    end

    should "not expand abbreviations of empty tags in TagAlias.to_aliased" do
      create(:tag, name: "hair_ribbon", post_count: 0)

      assert_equal(["/hr"], TagAlias.to_aliased(["/hr"]))
    end

    context "saved searches" do
      should "move saved searches" do
        @ss1 = create(:saved_search, query: "123 ... 456", user: CurrentUser.user)
        @ss2 = create(:saved_search, query: "123 -... 456", user: CurrentUser.user)
        @ss3 = create(:saved_search, query: "123 ~... 456", user: CurrentUser.user)
        @ss4 = create(:saved_search, query: "... 456", user: CurrentUser.user)
        @ss5 = create(:saved_search, query: "123 ...", user: CurrentUser.user)

        TagAlias.approve!(antecedent_name: "...", consequent_name: "bbb", approver: @admin)

        assert_equal("123 bbb 456", @ss1.reload.query)
        assert_equal("123 -bbb 456", @ss2.reload.query)
        assert_equal("123 ~bbb 456", @ss3.reload.query)
        assert_equal("bbb 456", @ss4.reload.query)
        assert_equal("123 bbb", @ss5.reload.query)
      end

      should "merge saved searches that become duplicates" do
        @ss1 = create(:saved_search, query: "aaa", label_string: "baz foo", user: CurrentUser.user)
        @ss2 = create(:saved_search, query: "bbb", label_string: "bar foo", user: CurrentUser.user)
        @ss3 = create(:saved_search, query: "aaa", user: create(:user))

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(false, SavedSearch.exists?(@ss1.id))
        assert_equal("bbb", @ss2.reload.query)
        assert_equal(%w[bar foo baz], @ss2.labels)
        assert_equal("bbb", @ss3.reload.query)
      end

      should "merge the labels of saved searches that become duplicates even if they go over the label limit" do
        @ss1 = create(:saved_search, query: "aaa", labels: (1..15).map { |n| "a#{n}" }, user: CurrentUser.user)
        @ss2 = create(:saved_search, query: "bbb", labels: (1..15).map { |n| "b#{n}" }, user: CurrentUser.user)

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(false, SavedSearch.exists?(@ss1.id))
        assert_equal(30, @ss2.reload.labels.size)
      end

      should "not fail if user has a saved search that is too long" do
        ss = build(:saved_search, query: SavedSearch::MAX_TAGS.succ.times.map { |n| "tag#{n}" }.join(" "))
        ss.save!(validate: false)

        TagAlias.approve!(antecedent_name: "tag0", consequent_name: "new_tag", approver: @admin)

        assert_equal(true, ss.reload.query.split.include?("new_tag"))
      end
    end

    context "blacklists" do
      should "move blacklists" do
        @u1 = create(:user, blacklisted_tags: "111 ... 222")
        @u2 = create(:user, blacklisted_tags: "111 -... -222")
        @u3 = create(:user, blacklisted_tags: "111 ~... ~222")
        @u4 = create(:user, blacklisted_tags: "... 222")
        @u5 = create(:user, blacklisted_tags: "111 ...")
        @u6 = create(:user, blacklisted_tags: "111 222\n\n... 333\n")
        @u7 = create(:user, blacklisted_tags: "111 ...\r\n222 333\n")

        TagAlias.approve!(antecedent_name: "...", consequent_name: "aaa", approver: @admin)

        assert_equal("111 aaa 222", @u1.reload.blacklisted_tags)
        assert_equal("111 -aaa -222", @u2.reload.blacklisted_tags)
        assert_equal("111 ~aaa ~222", @u3.reload.blacklisted_tags)
        assert_equal("aaa 222", @u4.reload.blacklisted_tags)
        assert_equal("111 aaa", @u5.reload.blacklisted_tags)
        assert_equal("111 222\n\naaa 333", @u6.reload.blacklisted_tags)
        assert_equal("111 aaa\n222 333", @u7.reload.blacklisted_tags)
      end

      should "not fail if the user has too many blacklisted tags" do
        user = build(:user, blacklisted_tags: User::MAX_BLACKLIST_TAGS.succ.times.map { |n| "tag#{n}" }.join("\n"))
        user.save!(validate: false)

        TagAlias.approve!(antecedent_name: "tag0", consequent_name: "new_tag", approver: @admin)

        assert_equal(true, user.reload.blacklisted_tags.split.include?("new_tag"))
      end

      should "keep the prefix of blacklisted tags at the start of a line" do
        user = create(:user, blacklisted_tags: "foo\nbar foo baz\n-foo\n~foo\nfoo_bar")

        TagAlias.approve!(antecedent_name: "foo", consequent_name: "new_tag", approver: @admin)

        assert_equal("new_tag\nbar new_tag baz\n-new_tag\n~new_tag\nfoo_bar", user.reload.blacklisted_tags)
      end
    end

    should "update any affected posts when saved" do
      post1 = create(:post, tag_string: "aaa bbb")
      post2 = create(:post, tag_string: "ccc ddd")

      TagAlias.approve!(antecedent_name: "aaa", consequent_name: "ccc", approver: @admin)

      assert_equal("bbb ccc", post1.reload.tag_string)
      assert_equal("ccc ddd", post2.reload.tag_string)
      assert_equal(User.system, post1.versions.last.updater)
      assert_equal(CurrentUser.user, post2.versions.last.updater)
    end

    should "not validate for transitive relations" do
      create(:tag_alias, antecedent_name: "bbb", consequent_name: "ccc")

      assert_difference("TagAlias.count", 0) do
        ta2 = build(:tag_alias, antecedent_name: "aaa", consequent_name: "bbb")
        ta2.save
        assert(ta2.errors.any?, "Tag alias should be invalid")
        assert_equal("bbb is already aliased to ccc", ta2.errors.full_messages.join)
      end
    end

    context "when the tags have wikis" do
      should "rename the old wiki if there is no conflict" do
        @wiki = create(:wiki_page, title: "aaa")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("bbb", @wiki.reload.title)
      end

      should "merge existing wikis if there is a conflict" do
        @wiki1 = create(:wiki_page, title: "aaa", other_names: "111 222", body: "first")
        @wiki2 = create(:wiki_page, title: "bbb", other_names: "111 333", body: "second")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(true, @wiki1.reload.is_deleted)
        assert_equal([], @wiki1.other_names)
        assert_equal("This tag has been moved to [[#{@wiki2.title}]].", @wiki1.body)

        assert_equal(false, @wiki2.reload.is_deleted)
        assert_equal(%w[111 333 222], @wiki2.other_names)
        assert_equal("second", @wiki2.body)
      end

      should "move the old wiki body to the new wiki if the new wiki has a blank body" do
        @wiki1 = create(:wiki_page, title: "aaa", other_names: "111 222", body: "first")
        @wiki2 = create(:wiki_page, title: "bbb", other_names: "111 333", body: "")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("This tag has been moved to [[#{@wiki2.title}]].", @wiki1.reload.body)
        assert_equal("first", @wiki2.reload.body)
      end

      should "keep the lock when moving a locked wiki body to the new wiki" do
        @wiki1 = create(:wiki_page, title: "aaa", body: "first", is_locked: true)
        @wiki2 = create(:wiki_page, title: "bbb", other_names: "333", body: "")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("first", @wiki2.reload.body)
        assert_equal(true, @wiki2.is_locked)
      end

      should "ignore the old wiki if it has been deleted" do
        @wiki1 = create(:wiki_page, title: "aaa", other_names: "111 222", body: "first", is_deleted: true)
        @wiki2 = create(:wiki_page, title: "bbb", other_names: "111 333", body: "second")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(true, @wiki1.reload.is_deleted)
        assert_equal(%w[111 222], @wiki1.other_names)
        assert_equal("first", @wiki1.body)

        assert_equal(false, @wiki2.reload.is_deleted)
        assert_equal(%w[111 333], @wiki2.other_names)
        assert_equal("second", @wiki2.body)
      end

      should "replace the body of a deleted new wiki with the old wiki body" do
        @wiki1 = create(:wiki_page, title: "aaa", body: "first")
        @wiki2 = create(:wiki_page, title: "bbb", body: "second", is_deleted: true)

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(false, @wiki2.reload.is_deleted)
        assert_equal("first", @wiki2.body)
      end

      should "keep the body of a deleted new wiki if the old wiki has no body" do
        @wiki1 = create(:wiki_page, title: "aaa", other_names: "111", body: "")
        @wiki2 = create(:wiki_page, title: "bbb", body: "second", is_deleted: true)

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(false, @wiki2.reload.is_deleted)
        assert_equal("second", @wiki2.body)
      end

      should "remove the moved notice from a deleted new wiki if the old wiki has no body" do
        @wiki1 = create(:wiki_page, title: "a_a", other_names: "111", body: "")
        @wiki2 = create(:wiki_page, title: "bbb", body: "This tag has been moved to [[a a]].", is_deleted: true)

        TagAlias.approve!(antecedent_name: "a_a", consequent_name: "bbb", approver: @admin)

        assert_equal(false, @wiki2.reload.is_deleted)
        assert_equal("", @wiki2.body)
      end

      should "rewrite links in other wikis to use the new tag" do
        @wiki = create(:wiki_page, body: "foo [[aaa]] bar")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("foo [[bbb]] bar", @wiki.reload.body)
      end

      should "rewrite links to a section of the wiki to use the new tag" do
        @wiki = create(:wiki_page, body: "foo [[aaa#History]] bar")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("foo [[bbb#History]] bar", @wiki.reload.body)
      end

      should "not fail to rewrite wikis if the wiki page is too long" do
        @wiki = build(:wiki_page, body: "foo [[aaa]] bar #{"x" * WikiPage::MAX_WIKI_LENGTH}")
        @wiki.save!(validate: false)

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("foo [[bbb]] bar #{"x" * WikiPage::MAX_WIKI_LENGTH}", @wiki.reload.body)
      end

      should "rewrite links in pool descriptions to use the new tag" do
        @pool = create(:pool, description: "foo [[aaa]] bar")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("foo [[bbb]] bar", @pool.reload.description)
      end

      should "not fail to rewrite pool descriptions if the pool description is too long" do
        @pool = build(:pool, description: "foo [[aaa]] bar #{"x" * Pool::MAX_DESCRIPTION_LENGTH}")
        @pool.save!(validate: false)

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("foo [[bbb]] bar #{"x" * Pool::MAX_DESCRIPTION_LENGTH}", @pool.reload.description)
      end

      should "move the wiki's text back when an alias is reversed" do
        wiki = as(@admin) { create(:wiki_page, title: "ccc", body: "real ccc") }
        as(@admin) { create(:wiki_page, title: "ddd", body: "real ddd") }

        create_bur!("alias ccc -> ddd", @admin)
        create_bur!("alias ddd -> ccc", @admin)

        assert_equal(false, wiki.reload.is_deleted)
        assert_equal("real ddd", wiki.body)
      end
    end

    context "when the tags have artist entries" do
      should "rename the old artist entry if there is no conflict" do
        @artist = create(:artist, name: "aaa")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("bbb", @artist.reload.name)
      end

      should "merge existing artists if there is a conflict" do
        @tag = create(:tag, name: "aaa", category: Tag.categories.artist)
        @artist1 = create(:artist, name: "aaa", group_name: "g_aaa", other_names: "111 222", url_string: "https://x.com/111\n-https://x.com/222")
        @artist2 = create(:artist, name: "bbb", other_names: "111 333", url_string: "https://x.com/111\n-https://x.com/333\nhttps://x.com/444")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(true, @artist1.reload.is_deleted)
        assert_equal([@artist2.name], @artist1.other_names)
        assert_equal("", @artist1.group_name)
        assert_equal([], @artist1.url_array)

        assert_equal(false, @artist2.reload.is_deleted)
        assert_equal(%w[111 333 222 aaa], @artist2.other_names)
        assert_equal("g_aaa", @artist2.group_name)
        assert_equal(%w[-https://x.com/222 -https://x.com/333 https://x.com/111 https://x.com/444], @artist2.url_array)
      end

      should "move the names and URLs back when an alias between two artists is reversed" do
        @artist1 = create(:artist, name: "aaa", other_names: ["n1"], url_string: "https://x.com/a1")
        @artist2 = create(:artist, name: "bbb", other_names: ["n2"], url_string: "https://x.com/b1")

        create_bur!("alias aaa -> bbb", @admin)
        create_bur!("alias bbb -> aaa", @admin)

        assert_equal(false, @artist1.reload.is_deleted)
        assert_equal(%w[bbb n1 n2], @artist1.other_names.sort)
        assert_equal(%w[https://x.com/a1 https://x.com/b1], @artist1.url_array)

        assert_equal(true, @artist2.reload.is_deleted)
        assert_equal(["aaa"], @artist2.other_names)
        assert_equal([], @artist2.url_array)
      end

      should "keep the new artist's group name if both artists have one" do
        create(:artist, name: "aaa", group_name: "g_aaa")
        @new_artist = create(:artist, name: "bbb", group_name: "g_bbb")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal("g_bbb", @new_artist.reload.group_name)
      end

      should "move the is_banned flag from the old artist entry to the new artist entry" do
        @old_artist = create(:artist, name: "old_artist", is_banned: true)
        @new_artist = create(:artist, name: "new_artist", is_banned: false)

        TagAlias.approve!(antecedent_name: "old_artist", consequent_name: "new_artist", approver: @admin)

        assert_equal(true, @new_artist.reload.is_banned)
        assert_equal(false, @old_artist.reload.is_banned)
      end

      should "ignore the old artist if it has been deleted" do
        @artist1 = create(:artist, name: "aaa", group_name: "g_aaa", other_names: "111 222", url_string: "https://x.com/111\n-https://x.com/222", is_deleted: true)
        @artist2 = create(:artist, name: "bbb", other_names: "111 333", url_string: "https://x.com/111\n-https://x.com/333\nhttps://x.com/444")

        TagAlias.approve!(antecedent_name: "aaa", consequent_name: "bbb", approver: @admin)

        assert_equal(true, @artist1.reload.is_deleted)
        assert_equal(%w[111 222], @artist1.other_names)
        assert_equal("g_aaa", @artist1.group_name)
        assert_equal(%w[-https://x.com/222 https://x.com/111], @artist1.url_array)

        assert_equal(false, @artist2.reload.is_deleted)
        assert_equal(%w[111 333], @artist2.other_names)
        assert_equal("", @artist2.group_name)
        assert_equal(%w[-https://x.com/333 https://x.com/111 https://x.com/444], @artist2.url_array)
      end
    end

    should "push the consequent's category to the antecedent if the antecedent is general" do
      tag1 = create(:tag, name: "general", category: 0)
      tag2 = create(:tag, name: "artist", category: 1)

      TagAlias.approve!(antecedent_name: "general", consequent_name: "artist", approver: @admin)

      assert_equal(1, tag1.reload.category)
      assert_equal(1, tag2.reload.category)
    end

    should "push the antecedent's category to the consequent if the consequent is general" do
      tag1 = create(:tag, name: "artist", category: 1)
      tag2 = create(:tag, name: "general", category: 0)

      TagAlias.approve!(antecedent_name: "artist", consequent_name: "general", approver: @admin)

      assert_equal(1, tag1.reload.category)
      assert_equal(1, tag2.reload.category)
    end

    should "not change either tag category when neither the antecedent or consequent are general" do
      tag1 = create(:tag, name: "character", category: 4)
      tag2 = create(:tag, name: "copyright", category: 3)

      TagAlias.approve!(antecedent_name: "character", consequent_name: "copyright", approver: @admin)

      assert_equal(4, tag1.reload.category)
      assert_equal(3, tag2.reload.category)
    end

    should "automatically remove a redundant implication" do
      ti = create(:tag_implication, antecedent_name: "new_asuka", consequent_name: "asuka", status: "active")
      create(:tag_alias, antecedent_name: "new_asuka", consequent_name: "asuka", status: "active")

      assert_equal("deleted", ti.reload.status)
      assert_equal(0, ti.mod_actions.count)
    end
  end
end
