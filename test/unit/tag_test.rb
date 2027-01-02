require "test_helper"

class TagTest < ActiveSupport::TestCase
  context "A tag category fetcher" do
    should "fetch for multiple tags" do
      create(:artist_tag, name: "aaa")
      create(:copyright_tag, name: "bbb")
      categories = Tag.categories_for(%w[aaa bbb ccc])
      assert_equal(Tag.categories.artist, categories["aaa"])
      assert_equal(Tag.categories.copyright, categories["bbb"])
      assert_equal(0, categories["ccc"])
    end

    should "expire cached categories after 3 hours" do
      assert_equal({ "uncached_tag" => 0 }, Tag.categories_for(["uncached_tag"]))
      Tag.insert!({ name: "uncached_tag", category: Tag.categories.artist }) # rubocop:disable Rails/SkipsModelValidations -- skip the callback that updates the cached category

      travel(2.hours)
      assert_equal({ "uncached_tag" => 0 }, Tag.categories_for(["uncached_tag"]))

      travel(2.hours)
      assert_equal({ "uncached_tag" => Tag.categories.artist }, Tag.categories_for(["uncached_tag"]))
    end
  end

  context "Translating tags from other sites" do
    setup do
      create(:tag, name: "scenery", post_count: 1)
      create(:tag, name: "test_paper", post_count: 1)
      create(:tag, name: "foo", post_count: 1)
      create(:tag, name: "empty", post_count: 0)
      create(:tag, name: "deleted", post_count: 1)
      create(:wiki_page, title: "scenery", other_names: ["風景"])
      create(:wiki_page, title: "deleted", other_names: ["削除"], is_deleted: true)
      create(:tag_alias, antecedent_name: "test", consequent_name: "test_paper")
    end

    should "translate tags by wiki other names, aliases and tag names" do
      translated = Tag.translate(%w[風景 test FOO empty 削除 unknown _]).transform_values { it.map(&:name) }

      assert_equal({ "風景" => %w[scenery], "test" => %w[test_paper], "FOO" => %w[foo], "empty" => [], "削除" => [], "unknown" => [], "_" => [] }, translated)
    end
  end

  context "A tag category mapping" do
    should "exist" do
      assert_nothing_raised { Tag.categories }
    end

    should "have convenience methods for the four main categories" do
      assert_equal(0, Tag.categories.general)
      assert_equal(1, Tag.categories.artist)
      assert_equal(3, Tag.categories.copyright)
      assert_equal(4, Tag.categories.character)
      assert_equal(5, Tag.categories.meta)
    end

    should "have a regular expression for matching category names and shortcuts" do
      regexp = Tag.categories.regexp

      assert_match(regexp, "artist")
      assert_match(regexp, "art")
      assert_match(regexp, "copyright")
      assert_match(regexp, "copy")
      assert_match(regexp, "co")
      assert_match(regexp, "character")
      assert_match(regexp, "char")
      assert_match(regexp, "ch")
      assert_match(regexp, "meta")
      assert_no_match(regexp, "c")
      assert_no_match(regexp, "woodle")
    end

    should "map a category name to its value" do
      assert_equal(0, Tag.categories.value_for("general"))
      assert_equal(0, Tag.categories.value_for("gen"))
      assert_equal(1, Tag.categories.value_for("artist"))
      assert_equal(1, Tag.categories.value_for("art"))
      assert_equal(5, Tag.categories.value_for("meta"))
      assert_equal(4, Tag.categories.value_for("4"))
      assert_nil(Tag.categories.value_for("2"))
      assert_nil(Tag.categories.value_for("unknown"))
    end
  end

  context "A tag" do
    should "be a general tag by default" do
      assert_equal(Tag.categories.general, Tag.new.category)
    end

    should "know its category name" do
      @tag = create(:artist_tag)
      assert_equal("Artist", @tag.category_name)
    end

    should "capitalize only the names of characters and copyrights" do
      assert_equal("Hatsune Miku", build(:character_tag, name: "hatsune_miku").proper_name)
      assert_equal("Kantai Collection", build(:copyright_tag, name: "kantai_collection").proper_name)
      assert_equal("long hair", build(:tag, name: "long_hair").proper_name)
      assert_equal("ebifurya", build(:artist_tag, name: "ebifurya").proper_name)
    end

    should "reset its category after updating" do
      tag = create(:artist_tag)
      assert_equal(Tag.categories.artist, Cache.read("tag-category:#{Cache.hash(tag.name)}"))

      tag.update!(category: Tag.categories.copyright, updater: create(:user))
      assert_equal(Tag.categories.copyright, Cache.read("tag-category:#{Cache.hash(tag.name)}"))
    end

    should "not update the category cache or enqueue post count updates if the transaction rolls back" do
      tag = create(:artist_tag, post_count: 1)
      assert_equal(Tag.categories.artist, Cache.read("tag-category:#{Cache.hash(tag.name)}"))

      assert_no_enqueued_jobs(only: UpdateTagCategoryPostCountsJob) do
        Tag.transaction(requires_new: true) do
          tag.update!(category: Tag.categories.copyright, updater: create(:user))
          raise ActiveRecord::Rollback
        end
      end

      assert_equal(Tag.categories.artist, Cache.read("tag-category:#{Cache.hash(tag.name)}"))
    end
  end

  context "When a tag is created" do
    should "not create a new version" do
      tag = create(:tag, category: Tag.categories.character)

      assert_equal(0, tag.versions.count)
    end
  end

  context "When a tag is updated" do
    should "create the initial version before the new version" do
      user = create(:user)
      tag = create(:tag, created_at: 1.year.ago, updated_at: 6.months.ago)
      tag.update!(updater: user, category: Tag.categories.character, is_deprecated: true)

      assert_equal(2, tag.versions.count)

      assert_equal(1, tag.first_version.version)
      assert_equal(tag.updated_at_before_last_save.round(4), tag.first_version.created_at.round(4))
      assert_equal(tag.updated_at_before_last_save.round(4), tag.first_version.updated_at.round(4))
      assert_nil(tag.first_version.updater)
      assert_nil(tag.first_version.previous_version)
      assert_equal(Tag.categories.general, tag.first_version.category)
      assert_equal(false, tag.first_version.is_deprecated)

      assert_equal(2, tag.last_version.version)
      assert_equal(user, tag.last_version.updater)
      assert_equal(tag.first_version, tag.last_version.previous_version)
      assert_equal(Tag.categories.character, tag.last_version.category)
      assert_equal(true, tag.last_version.is_deprecated)
    end
  end

  context "When a tag is updated twice by the same user" do
    should "not merge the edits" do
      updated_at = 6.months.ago
      user = create(:user)
      tag = create(:tag, created_at: 1.year.ago, updated_at: updated_at)
      travel_to(1.minute.ago) { tag.update!(updater: user, category: Tag.categories.character, is_deprecated: true) }
      tag.update!(updater: user, category: Tag.categories.copyright)

      assert_equal(3, tag.versions.count)

      assert_equal(1, tag.versions[0].version)
      assert_equal(updated_at.round(4), tag.versions[0].created_at.round(4))
      assert_equal(updated_at.round(4), tag.versions[0].updated_at.round(4))
      assert_nil(tag.versions[0].updater)
      assert_nil(tag.versions[0].previous_version)
      assert_equal(Tag.categories.general, tag.versions[0].category)
      assert_equal(false, tag.versions[0].is_deprecated)

      assert_equal(2, tag.versions[1].version)
      assert_equal(user, tag.versions[1].updater)
      assert_equal(tag.versions[0], tag.versions[1].previous_version)
      assert_equal(Tag.categories.character, tag.versions[1].category)
      assert_equal(true, tag.versions[1].is_deprecated)

      assert_equal(3, tag.versions[2].version)
      assert_equal(user, tag.versions[2].updater)
      assert_equal(tag.versions[1], tag.versions[2].previous_version)
      assert_equal(Tag.categories.copyright, tag.versions[2].category)
      assert_equal(true, tag.versions[2].is_deprecated)
    end
  end

  context "A tag" do
    should "only be a metatag if it begins with a metatag name" do
      assert_equal(true, Tag.new(name: "score:>5").metatag?)
      assert_equal(true, Tag.new(name: "ORDER:score").metatag?)
      assert_equal(false, Tag.new(name: "idolmaster").metatag?)
      assert_equal(false, Tag.new(name: "high_score").metatag?)
      assert_equal(false, Tag.new(name: "ſcore:>5").metatag?)
      assert_equal(false, Tag.new(name: "score").metatag?)
    end

    should "not raise an error for a fuzzy search longer than 255 characters" do
      create(:tag, name: "xxx", post_count: 1)
      name = "x" * 300

      assert_equal([], Tag.search({ fuzzy_name_matches: name, order: "similarity" }, User.anonymous).to_a)
      assert_equal([], Tag.autocorrect_matches(name).to_a)
    end

    should "be found when one exists" do
      tag = create(:tag)
      assert_difference("Tag.count", 0) do
        Tag.find_or_create_by_name(tag.name)
      end
    end

    should "change the type for an existing tag" do
      tag = create(:tag)

      assert_difference("Tag.count", 0) do
        assert_equal(Tag.categories.general, tag.category)
        Tag.find_or_create_by_name(tag.name, category: "artist", current_user: create(:builder_user))
        assert_equal(Tag.categories.artist, tag.reload.category)
      end
    end

    should "change category when the tag is small enough to be changed by a builder" do
      tag = create(:tag, post_count: 200)
      Tag.find_or_create_by_name(tag.name, category: "artist", current_user: create(:builder_user))

      assert_equal(Tag.categories.artist, tag.reload.category)
    end

    should "not change category when the tag is too large to be changed by a builder" do
      tag = create(:tag, post_count: 201)
      Tag.find_or_create_by_name(tag.name, category: "artist", current_user: create(:builder_user))

      assert_equal(0, tag.reload.category)
    end

    should "not change category when the tag is too large to be changed by a member" do
      tag = create(:tag, post_count: 51)
      Tag.find_or_create_by_name(tag.name, category: "artist", current_user: create(:member_user))

      assert_equal(0, tag.reload.category)
    end

    should "not change category if the tag is aliased" do
      t1 = create(:tag, name: "ff7", category: Tag.categories.copyright)
      t2 = create(:tag, name: "final_fantasy_vii", category: Tag.categories.copyright)
      ta = create(:tag_alias, antecedent_name: "ff7", consequent_name: "final_fantasy_vii")

      t1.reload.category = Tag.categories.character

      assert_equal(false, t1.valid?)
      assert_equal(["Can't change the category of an aliased tag"], t1.errors[:base])
    end

    should "not change category of an artist tag" do
      tag = create(:tag, category: Tag.categories.artist)
      create(:artist, name: tag.name)
      Tag.find_or_create_by_name(tag.name, category: "character", current_user: create(:admin_user))
      assert(tag.reload.artist?)
    end

    should "not create a tag in a non-artist category for a name with an artist entry" do
      artist = create(:artist)
      Tag.where(name: artist.name).delete_all
      tag = Tag.new(name: artist.name, category: Tag.categories.copyright)

      assert_equal(false, tag.valid?)
      assert_equal(["Artist tags must be in the Artist category"], tag.errors[:base])
    end

    should "update aliased tags when a tag is created in a non-general category" do
      t1 = create(:tag, name: "ff7", category: Tag.categories.general)
      create(:tag, name: "final_fantasy_vii")
      create(:tag_alias, antecedent_name: "ff7", consequent_name: "final_fantasy_vii")
      Tag.where(name: "final_fantasy_vii").delete_all
      create(:tag, name: "final_fantasy_vii", category: Tag.categories.copyright, updater: User.system)

      assert_equal("Copyright", t1.reload.category_name)
    end

    should "update post tag counts when the category is changed" do
      post = create(:post, tag_string: "test")
      assert_equal(1, post.tag_count_general)
      assert_equal(0, post.tag_count_character)

      Tag.find_or_create_by_name("test", category: "char", current_user: create(:builder_user))
      perform_enqueued_jobs(only: UpdateTagCategoryPostCountsJob)
      post.reload

      assert_equal(0, post.tag_count_general)
      assert_equal(1, post.tag_count_character)
    end

    should "update the tag counts of deleted posts without adding a post version" do
      post = create(:post, tag_string: "test", is_deleted: true)
      assert_equal(1, post.tag_count_general)
      assert_equal(1, post.versions.count)

      Tag.find_or_create_by_name("test", category: "char", current_user: create(:builder_user))
      perform_enqueued_jobs(only: UpdateTagCategoryPostCountsJob)
      post.reload

      assert_equal(0, post.tag_count_general)
      assert_equal(1, post.tag_count_character)
      assert_equal(true, post.is_deleted?)
      assert_equal(1, post.versions.count)
    end

    should "update aliased tags when the tag's category is changed" do
      t1 = create(:tag, name: "ff7", category: Tag.categories.general)
      t2 = create(:tag, name: "final_fantasy_vii", category: Tag.categories.general)
      ta = create(:tag_alias, antecedent_name: "ff7", consequent_name: "final_fantasy_vii")
      t2.update!(category: Tag.categories.copyright, updater: User.system)

      assert_equal("Copyright", t1.reload.category_name)
    end

    should "be created when one doesn't exist" do
      assert_difference("Tag.count", 1) do
        tag = Tag.find_or_create_by_name("hoge")
        assert_equal("hoge", tag.name)
        assert_equal(Tag.categories.general, tag.category)
        assert_equal(0, tag.versions.count)
      end
    end

    should "be created with the type when one doesn't exist" do
      assert_difference("Tag.count", 1) do
        tag = Tag.find_or_create_by_name("hoge", category: "artist", current_user: create(:builder_user))
        assert_equal("hoge", tag.name)
        assert_equal(Tag.categories.artist, tag.category)
        assert_equal(0, tag.versions.count)
      end
    end

    should "not raise an exception if the tag name is invalid" do
      tag = Tag.find_or_create_by_name("foo__bar")

      assert_equal(false, tag.valid?)
      assert_equal(["'foo__bar' cannot contain consecutive underscores"], tag.errors[:name])
    end

    should "parse tag names into words" do
      assert_equal(%w[very long hair], Tag.new(name: "very_long_hair").words)

      assert_equal(%w[k - on !], Tag.split_words("k-on!"))
      assert_equal(%w[. hack //], Tag.split_words(".hack//"))
      assert_equal(%w[re : zero], Tag.split_words("re:zero"))
      assert_equal(%w[# compass], Tag.split_words("#compass"))
      assert_equal(%w[. hack // g . u .], Tag.split_words(".hack//g.u."))
      assert_equal(%w[me ! me ! me !], Tag.split_words("me!me!me!"))
      assert_equal(%w[d . gray - man], Tag.split_words("d.gray-man"))
      assert_equal(%w[steins ; gate], Tag.split_words("steins;gate"))
      assert_equal(%w[tiger _&_ bunny], Tag.split_words("tiger_&_bunny"))
      assert_equal(%w[ssss . gridman], Tag.split_words("ssss.gridman"))
      assert_equal(%w[yu - gi - oh !_ 5d's], Tag.split_words("yu-gi-oh!_5d's"))
      assert_equal(%w[don't _ say _" lazy "], Tag.split_words(%q{don't_say_"lazy"}))
      assert_equal(%w[jack - o '- lantern], Tag.split_words("jack-o'-lantern"))
      assert_equal(%w[d . va _( overwatch )], Tag.split_words("d.va_(overwatch)"))
      assert_equal(%w[rosario + vampire], Tag.split_words("rosario+vampire"))
      assert_equal(%w[girls '_ frontline], Tag.split_words("girls'_frontline"))
      assert_equal(%w[fate / grand _ order], Tag.split_words("fate/grand_order"))
      assert_equal(%w[yorha _ no ._ 2 _ type _ b], Tag.split_words("yorha_no._2_type_b"))
      assert_equal(%w[love _ live !_ sunshine !!], Tag.split_words("love_live!_sunshine!!"))
      assert_equal(%w[jeanne _ d'arc _ alter _( ver ._ shinjuku _ 1999 )_( fate )], Tag.split_words("jeanne_d'arc_alter_(ver._shinjuku_1999)_(fate)"))
      assert_equal(%w[kaguya - sama _ wa _ kokurasetai _~ tensai - tachi _ no _ renai _ zunousen ~], Tag.split_words("kaguya-sama_wa_kokurasetai_~tensai-tachi_no_renai_zunousen~"))

      assert_equal(%w[k on], Tag.new(name: "k-on!").words)
      assert_equal(%w[hack], Tag.new(name: ".hack//").words)
      assert_equal(%w[nyoro~n], Tag.new(name: "nyoro~n").words)
      assert_equal(%w[re zero], Tag.new(name: "re:zero").words)
      assert_equal(%w[compass], Tag.new(name: "#compass").words)
      assert_equal(%w[hack g u], Tag.new(name: ".hack//g.u.").words)
      assert_equal(%w[me me me], Tag.new(name: "me!me!me!").words)
      assert_equal(%w[d gray man], Tag.new(name: "d.gray-man").words)
      assert_equal(%w[steins gate], Tag.new(name: "steins;gate").words)
      assert_equal(%w[tiger bunny], Tag.new(name: "tiger_&_bunny").words)
      assert_equal(%w[ssss gridman], Tag.new(name: "ssss.gridman").words)
      assert_equal(%w[yu gi oh 5d's], Tag.new(name: "yu-gi-oh!_5d's").words)
      assert_equal(%w[don't say lazy], Tag.new(name: %q{don't_say_"lazy"}).words)
      assert_equal(%w[jack o lantern], Tag.new(name: "jack-o'-lantern").words)
      assert_equal(%w[d va overwatch], Tag.new(name: "d.va_(overwatch)").words)
      assert_equal(%w[rosario vampire], Tag.new(name: "rosario+vampire").words)
      assert_equal(%w[girls frontline], Tag.new(name: "girls'_frontline").words)
      assert_equal(%w[fate grand order], Tag.new(name: "fate/grand_order").words)
      assert_equal(%w[yorha no 2 type b], Tag.new(name: "yorha_no._2_type_b").words)
      assert_equal(%w[love live sunshine], Tag.new(name: "love_live!_sunshine!!").words)
      assert_equal(%w[jeanne d'arc alter ver shinjuku 1999 fate], Tag.new(name: "jeanne_d'arc_alter_(ver._shinjuku_1999)_(fate)").words)
      assert_equal(%w[kaguya sama wa kokurasetai tensai tachi no renai zunousen], Tag.new(name: "kaguya-sama_wa_kokurasetai_~tensai-tachi_no_renai_zunousen~").words)

      assert_equal(%w[:o], Tag.new(name: ":o").words)
      assert_equal(%w[o_o], Tag.new(name: "o_o").words)
      assert_equal(%w[^_^], Tag.new(name: "^_^").words)
      assert_equal(%w[^^^], Tag.new(name: "^^^").words)
      assert_equal(%w[c.c.], Tag.new(name: "c.c.").words)
      assert_equal(%w[\||/], Tag.new(name: '\||/').words)
      assert_equal(%w[\(^o^)/], Tag.new(name: '\(^o^)/').words)
      assert_equal(%w[<o>_<o>], Tag.new(name: "<o>_<o>").words)
      assert_equal(%w[<|>_<|>], Tag.new(name: "<|>_<|>").words)
      assert_equal(%w[k-----s], Tag.new(name: "k-----s").words)
      assert_equal(%w[m.u.g.e.n], Tag.new(name: "m.u.g.e.n").words)
    end

    context "during validation" do
      should_not allow_values(nil, "no").for(:is_deprecated).with_message("must be true or false")

      context "of the category" do
        should validate_inclusion_of(:category).in_array(TagCategory.category_ids)
        should_not allow_value("abc").for(:category).with_message("is not a number")
        should_not allow_value("1abc").for(:category).with_message("is not a number")
        should_not allow_value("1.9").for(:category).with_message("must be an integer")
      end

      context "of the name" do
        # tags with spaces or uppercase are allowed because they are normalized
        # to lowercase with underscores.
        should allow_value(" foo ").for(:name).on(:create)
        should allow_value("foo bar").for(:name).on(:create)
        should allow_value("FOO").for(:name).on(:create)

        should allow_value(":)").for(:name).on(:create)
        should allow_value(":(").for(:name).on(:create)
        should allow_value(";)").for(:name).on(:create)
        should allow_value(";(").for(:name).on(:create)
        should allow_value(">:)").for(:name).on(:create)
        should allow_value(">:(").for(:name).on(:create)

        should allow_value("foo_(bar)").for(:name).on(:create)
        should allow_value("foo_(bar_(baz))").for(:name).on(:create)

        should_not allow_value("").for(:name).on(:create)
        should_not allow_value("___").for(:name).on(:create)
        should_not allow_value("~foo").for(:name).on(:create)
        should_not allow_value("-foo").for(:name).on(:create)
        should_not allow_value("/foo").for(:name).on(:create)
        should_not allow_value("`foo").for(:name).on(:create)
        should_not allow_value("%foo").for(:name).on(:create)
        should_not allow_value("(foo").for(:name).on(:create)
        should_not allow_value(")foo").for(:name).on(:create)
        should_not allow_value("{foo").for(:name).on(:create)
        should_not allow_value("}foo").for(:name).on(:create)
        should_not allow_value("]foo").for(:name).on(:create)
        should_not allow_value("_foo").for(:name).on(:create)
        should_not allow_value("foo_").for(:name).on(:create)
        should_not allow_value("foo__bar").for(:name).on(:create)
        should_not allow_value("foo*bar").for(:name).on(:create)
        should_not allow_value("foo,bar").for(:name).on(:create)
        should_not allow_value("foo\abar").for(:name).on(:create)
        should_not allow_value("café").for(:name).on(:create)
        should_not allow_value("東方").for(:name).on(:create)
        should_not allow_value("FAV:blah").for(:name).on(:create)
        should allow_value("X" * 170).for(:name).on(:create)
        should_not allow_value("X" * 171).for(:name).on(:create)

        should_not allow_value("new").for(:name).on(:create)
        should_not allow_value("search").for(:name).on(:create)
        should_not allow_value("show_or_new").for(:name).on(:create)
        should_not allow_value("and").for(:name).on(:create)
        should_not allow_value("or").for(:name).on(:create)
        should_not allow_value("not").for(:name).on(:create)

        should_not allow_value("foo)").for(:name).on(:create)
        should_not allow_value("foo(").for(:name).on(:create)
        should_not allow_value("foo)(").for(:name).on(:create)
        should_not allow_value("foo(()").for(:name).on(:create)
        should_not allow_value("foo())").for(:name).on(:create)

        should_not allow_value("foo.json").for(:name).on(:create).with_message("'foo.json' cannot end with '.json'")
        should_not allow_value("foo.xml").for(:name).on(:create).with_message("'foo.xml' cannot end with '.xml'")
        should_not allow_values("foo.html", "FOO.HTML").for(:name).on(:create).with_message("'foo.html' cannot end with '.html'")
        should allow_values("foo.html5", "foo.jpg").for(:name).on(:create)

        metatags = PostQueryBuilder::METATAGS + TagCategory.mapping.keys
        metatags.each do |metatag|
          should_not allow_value("#{metatag}:foo").for(:name).on(:create)
        end

        context "a cosplay tag" do
          setup do
            create(:tag, name: "bkub", category: Tag.categories.artist)
            create(:tag, name: "fumimi", category: Tag.categories.character)
            create(:tag_alias, antecedent_name: "orin", consequent_name: "kaenbyou_rin")
            create(:tag, name: "hijiri_byakuren", category: Tag.categories.character, is_deprecated: true)
          end

          should allow_value("fumimi_(cosplay)").for(:name)
          should allow_value("new_tag_(cosplay)").for(:name)
          should_not allow_value("bkub_(cosplay)").for(:name)
          should_not allow_value("orin_(cosplay)").for(:name)
          should_not allow_value("hijiri_byakuren_(cosplay)").for(:name)
          should_not allow_value("or_(cosplay)").for(:name)
          should_not allow_value("foo.json_(cosplay)").for(:name)
        end
      end
    end
  end
end
