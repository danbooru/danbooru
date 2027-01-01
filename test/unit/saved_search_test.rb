require "test_helper"

class SavedSearchTest < ActiveSupport::TestCase
  setup do
    @user = create(:user)
    @mock_redis = MockRedis.new
    SavedSearch.stubs(:redis).returns(@mock_redis)
  end

  context ".labels_for" do
    setup do
      create(:saved_search, user: @user, label_string: "blah", query: "blah")
      create(:saved_search, user: @user, label_string: "zah", query: "zah")
    end

    should "fetch the labels used by a user" do
      assert_equal(%w[blah zah], SavedSearch.labels_for(@user.id))
    end
  end

  context ".queries_for" do
    setup do
      create(:tag_alias, antecedent_name: "bbb", consequent_name: "ccc", creator: @user)
      create(:saved_search, user: @user, label_string: "blah", query: "aaa")
      create(:saved_search, user: @user, label_string: "zah", query: "CCC BBB AAA")
      create(:saved_search, user: @user, label_string: "qux", query: " aaa  bbb  ccc ")
    end

    should "fetch the queries used by a user for a label" do
      assert_equal(%w[aaa], SavedSearch.queries_for(@user.id, label: "blah"))
    end

    should "fetch the queries used by a user without a label" do
      assert_equal(["aaa", "aaa ccc ccc"], SavedSearch.queries_for(@user.id))
    end

    should "return the same query for searches with the same quoted and unquoted metatags in a different order" do
      create(:saved_search, user: @user, label_string: "rating", query: 'rating:g rating:"g"')
      create(:saved_search, user: @user, label_string: "rating", query: 'rating:"g" rating:g')

      assert_equal(['rating:"g" rating:g'], SavedSearch.queries_for(@user.id, label: "rating"))
    end
  end

  context ".post_ids_for" do
    context "with a label" do
      setup do
        create(:saved_search, query: "a", labels: ["blah"], user: @user)
        create(:saved_search, query: "b", labels: ["blah"], user: @user)
        create(:saved_search, query: "c", labels: ["blah"], user: @user)

        create(:post, tag_string: "a")
        create(:post, tag_string: "b")
        create(:post, tag_string: "c")
      end

      context "without a primed cache" do
        should "return nothing" do
          post_ids = SavedSearch.post_ids_for(@user.id, label: "blah")
          assert_equal([], post_ids)
        end
      end

      context "with a primed cache" do
        setup do
          perform_enqueued_jobs do
            SavedSearch.post_ids_for(@user.id, label: "blah")
          end
        end

        should "fetch the post ids" do
          post_ids = SavedSearch.post_ids_for(@user.id, label: "blah")
          assert_equal(Post.pluck(:id).sort, post_ids.sort)
        end
      end
    end

    context "without a label" do
      setup do
        create(:saved_search, query: "a", user: @user)
        create(:saved_search, query: "b", user: @user)
        create(:saved_search, query: "c", user: @user)

        create(:post, tag_string: "a")
        create(:post, tag_string: "b")
        create(:post, tag_string: "c")
      end

      context "without a primed cache" do
        should "return nothing" do
          post_ids = SavedSearch.post_ids_for(@user.id)
          assert_equal([], post_ids)
        end
      end

      context "with a primed cache" do
        setup do
          perform_enqueued_jobs do
            SavedSearch.post_ids_for(@user.id)
          end
        end

        should "fetch the post ids" do
          post_ids = SavedSearch.post_ids_for(@user.id)
          assert_equal(Post.pluck(:id).sort, post_ids.sort)
        end
      end
    end
  end

  context "when Redis is down" do
    setup do
      SavedSearch.stubs(:redis).returns(Redis.new(url: "redis://127.0.0.1:1"))
      @saved_search = create(:saved_search, query: "a", labels: ["blah"], user: @user)
    end

    should "return no post ids" do
      assert_equal([], SavedSearch.post_ids_for(@user.id))
      assert_equal([], SavedSearch.post_ids_for(@user.id, label: "blah"))
    end

    should "not queue a job to populate the search" do
      assert_no_enqueued_jobs { SavedSearch.post_ids_for(@user.id) }
    end

    should "return nil for refreshed_at" do
      assert_nil(@saved_search.refreshed_at)
    end

    should "return 0 for cached_size" do
      assert_equal(0, @saved_search.cached_size)
    end
  end

  context "when Redis isn't configured" do
    should "act as if searches have no results" do
      SavedSearch.stubs(:redis).returns(nil)
      saved_search = create(:saved_search, query: "a", user: @user)

      freeze_time do
        assert_no_enqueued_jobs { assert_equal([], SavedSearch.post_ids_for(@user.id)) }
        assert_equal(Time.zone.now, saved_search.refreshed_at)
        assert_equal(0, saved_search.cached_size)
      end
    end
  end

  context "when Redis is loading its dataset after a restart" do
    setup do
      error = Redis::CommandError.new("LOADING Redis is loading the dataset in memory")
      @mock_redis.stubs(:exists?).raises(error)
      @mock_redis.stubs(:ttl).raises(error)
      @mock_redis.stubs(:sismember).raises(error)
      @saved_search = create(:saved_search, query: "a", labels: ["blah"], user: @user)
    end

    should "return no post ids" do
      assert_equal([], SavedSearch.post_ids_for(@user.id))
    end

    should "return nil for refreshed_at" do
      assert_nil(@saved_search.refreshed_at)
    end

    should "return 0 for cached_size" do
      assert_equal(0, @saved_search.cached_size)
    end
  end

  context "The #normalize_labels method" do
    subject { build(:saved_search) }

    should normalize_attribute(:labels).from(["FOO"]).to(["foo"])
    should normalize_attribute(:labels).from(["   foo"]).to(["foo"])
    should normalize_attribute(:labels).from(["foo   "]).to(["foo"])
    should normalize_attribute(:labels).from(["___foo"]).to(["foo"])
    should normalize_attribute(:labels).from(["foo___"]).to(["foo"])
    should normalize_attribute(:labels).from(["foo\n"]).to(["foo"])
    should normalize_attribute(:labels).from(["foo bar"]).to(["foo_bar"])
    should normalize_attribute(:labels).from(["foo   bar"]).to(["foo_bar"])
    should normalize_attribute(:labels).from(["foo___bar"]).to(["foo_bar"])
    should normalize_attribute(:labels).from([" _Foo Bar_ "]).to(["foo_bar"])
    should normalize_attribute(:labels).from(["Я"]).to(["я"])
    should normalize_attribute(:labels).from(["foo 1", "bar 2"]).to(["foo_1", "bar_2"])
    should normalize_attribute(:labels).from(["foo", nil, "", " ", "bar"]).to(["foo", "bar"])
    should normalize_attribute(:labels).from([nil, "", " "]).to([])
  end

  context "during validation" do
    subject { build(:saved_search, user: build(:gold_user)) }

    should allow_value("x" * 2500).for(:query)
    should allow_value((["x"] * 150).join(" ")).for(:query)

    should_not allow_value("x" * 2501).for(:query)
    should_not allow_value("字" * 1000).for(:query).with_message("can't be more than 2500 bytes long")
    should_not allow_value("random:abc").for(:query).with_message("'random:abc' must be a number")
    should_not allow_value("order:score order:id").for(:query)
    should_not allow_value((["x"] * 151).join(" ")).for(:query)

    should allow_value(["x" * 100]).for(:labels)
    should allow_value(["x"] * 20).for(:labels)

    should_not allow_value(["x" * 101]).for(:labels).with_message("can't have labels more than 100 characters long")
    should_not allow_value(["x"] * 21).for(:labels)

    context "of a duplicate query" do
      setup do
        @user = create(:user)
        @saved_search = create(:saved_search, user: @user, query: "bkub")
      end

      should "not allow the same user to save the same query twice" do
        saved_search = build(:saved_search, user: @user, query: " BKUB ")

        assert_equal(false, saved_search.valid?)
        assert_equal(["Query has already been saved"], saved_search.errors.full_messages)
      end

      should "not allow changing a query to one the user has already saved" do
        saved_search = create(:saved_search, user: @user, query: "touhou")

        assert_equal(false, saved_search.update(query: "bkub"))
        assert_equal(["Query has already been saved"], saved_search.errors.full_messages)
      end

      should "allow other users to save the same query" do
        assert_equal(true, build(:saved_search, user: create(:user), query: "bkub").valid?)
      end

      should "not allow duplicates in the database when validations are skipped" do
        assert_raises(ActiveRecord::RecordNotUnique) do
          build(:saved_search, user: @user, query: "bkub").save!(validate: false)
        end
      end
    end
  end

  context "Populating a saved search" do
    setup do
      @saved_search = create(:saved_search, query: "bkub", user: @user)
      @post = create(:post, tag_string: "bkub")
    end

    should "work for a single tag search" do
      SavedSearch.populate("bkub")
      assert_equal([@post.id], SavedSearch.post_ids_for(@user.id))
    end

    should "work for a tag search returning no posts" do
      SavedSearch.populate("does_not_exist")
      assert_equal([], SavedSearch.post_ids_for(@user.id))
    end

    should "not leave cached posts without an expiry if the connection drops before it can be set" do
      @mock_redis.stubs(:expire).raises(Redis::ConnectionError)

      begin
        SavedSearch.populate("bkub")
      rescue Redis::ConnectionError
        nil
      end

      assert_not_equal(-1, @mock_redis.ttl("search:bkub"))
    end

    should "cache searches that return no posts" do
      @saved_search.update!(query: "does_not_exist")
      SavedSearch.populate("does_not_exist")

      assert_no_enqueued_jobs do
        assert_equal([], SavedSearch.post_ids_for(@user.id))
      end
      assert_equal(0, @saved_search.cached_size)
      assert_not_nil(@saved_search.refreshed_at)
    end

    should "cache invalid searches as having no results" do
      @saved_search.query = "random:abc"
      @saved_search.save!(validate: false)
      SavedSearch.populate("random:abc")

      assert_no_enqueued_jobs do
        assert_equal([], SavedSearch.post_ids_for(@user.id))
      end
    end

    should "cache searches with invalid metatag values as having no results" do
      @saved_search.query = "-score:foo"
      @saved_search.save!(validate: false)
      SavedSearch.populate("-score:foo")

      assert_no_enqueued_jobs do
        assert_equal([], SavedSearch.post_ids_for(@user.id))
      end
    end

    should "not allow users to perform privileged searches" do
      @flag = create(:post_flag)
      @saved_search = create(:saved_search, query: "flagger:#{@flag.creator.name}", user: @user)
      SavedSearch.populate("flagger:#{@flag.creator.name}")
      assert_equal([], SavedSearch.post_ids_for(@user.id))
    end
  end

  context "Creating a saved search" do
    setup do
      create(:tag_alias, antecedent_name: "zzz", consequent_name: "yyy", creator: @user)
      @saved_search = @user.saved_searches.create(query: " ZZZ xxx ")
    end

    should "normalize the query aside from the order" do
      assert_equal("yyy xxx", @saved_search.query)
    end

    should "keep the parentheses around an OR group that's in doubled parentheses" do
      saved_search = create(:saved_search, query: "((touhou or vocaloid)) solo")

      assert_equal("(touhou or vocaloid) solo", saved_search.query)
      assert_equal("(touhou or vocaloid) solo", saved_search.normalized_query)
    end

    should "keep the meaning of quoted and escaped metatag values" do
      pool_post = create(:post, tag_string: "ccc")
      other_pool_post = create(:post, tag_string: "ddd")
      quote_post = create(:post, tag_string: "eee", source: 'a "b" c')
      space_post = create(:post, tag_string: "fff", source: "foo bar")
      create(:post, tag_string: "fff", source: "foo")
      as(@user) { create(:pool, name: "My_Pool_(Series)", post_ids: [pool_post.id, other_pool_post.id]) }

      searches = {
        '(pool:"My_Pool_(Series)" ccc) or eee' => [quote_post, pool_post],
        %q{source:'a "b" c' eee} => [quote_post],
        '(source:foo\ bar fff) or ddd' => [space_post, other_pool_post],
      }

      searches.each do |query, posts|
        saved_search = create(:saved_search, user: @user, query: query)
        assert_equal(posts, Post.system_tag_match(saved_search.query).to_a)
        assert_equal(posts, Post.system_tag_match(saved_search.normalized_query).to_a)
      end
    end

    should "normalize the label string" do
      @saved_search.label_string = "Foo Bar"
      assert_equal(%w[foo bar], @saved_search.labels)

      @saved_search.labels = ["Artist 1", "Artist 2"]
      assert_equal(%w[artist_1 artist_2], @saved_search.labels)
    end
  end

  context "A saved search for a Member" do
    should "not allow more tags than the user can search for" do
      saved_search = build(:saved_search, user: @user, query: "a b c d")

      assert_equal(false, saved_search.valid?)
      assert_equal(["Query can't have more than 3 tags"], saved_search.errors.full_messages)
    end

    should "not allow invalid metatag values" do
      saved_search = build(:saved_search, user: @user, query: "-score:foo")

      assert_equal(false, saved_search.valid?)
      assert_equal(["Query 'foo' is not a valid integer"], saved_search.errors.full_messages)
    end

    should "allow as many tags as the user can search for" do
      assert_equal(true, build(:saved_search, user: @user, query: "a b c").valid?)
    end

    should "allow editing the labels of an existing search with more tags" do
      saved_search = build(:saved_search, user: @user, query: "a b c d")
      saved_search.save!(validate: false)

      assert_equal(true, saved_search.update(label_string: "foo"))
    end
  end

  context "A saved search with more than 20 labels after a merge" do
    setup do
      @saved_search = build(:saved_search, user: @user, labels: (1..30).map { |n| "label#{n}" })
      @saved_search.save!(validate: false)
    end

    should "allow removing labels" do
      assert_equal(true, @saved_search.update(labels: @saved_search.labels.drop(1)))
    end

    should "allow replacing a label" do
      assert_equal(true, @saved_search.update(labels: @saved_search.labels.drop(1) + ["new"]))
    end

    should "not allow adding more labels" do
      assert_equal(false, @saved_search.update(labels: @saved_search.labels + ["new"]))
      assert_equal(["Labels can't have more than 20 labels"], @saved_search.errors.full_messages)
    end
  end

  context "A user with max saved searches" do
    setup do
      @user = create(:gold_user)
      User.any_instance.stubs(:max_saved_searches).returns(1)
      @ss1 = create(:saved_search, user: @user)
    end

    should "not be able to create another saved search" do
      @ss2 = build(:saved_search, user: @user)

      assert_equal(false, @ss2.valid?)
      assert_equal(["You can only have up to 1 saved search"], @ss2.errors.full_messages)
    end

    should "be able to edit existing saved searches" do
      @ss1.update!(query: "blah")

      assert_equal(true, @ss1.valid?)
      assert_equal("blah", @ss1.query)
    end
  end
end
