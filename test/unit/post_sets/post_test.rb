require "test_helper"

module PostSets
  class PostTest < ActiveSupport::TestCase
    context "In all cases" do
      setup do
        @user = create(:user)
        CurrentUser.user = @user

        @post1 = create(:post, tag_string: "a")
        @post2 = create(:post, tag_string: "b")
        @post3 = create(:post, tag_string: "c")
      end

      teardown do
        CurrentUser.user = nil
      end

      context "the popular tags" do
        setup do
          Danbooru.config.stubs(:reportbooru_server).returns("http://localhost:1234")
        end

        should "use the date in the site's time zone, not the server's or the user's" do
          travel_to(Time.zone.local(2026, 11, 7, 20, 0)) do
            stub_request(:get, "http://localhost:1234/post_searches/rank?date=2026-11-07").to_return_json(body: [["a", 100]])

            assert_equal(["a"], PostSets::Post.new("").popular_tags.map(&:name))
            assert_equal(["a"], Time.use_zone("Tokyo") { PostSets::Post.new("").popular_tags.map(&:name) })
          end
        end

        should "use yesterday's searches until an hour after midnight" do
          stub_request(:get, "http://localhost:1234/post_searches/rank?date=2026-11-07").to_return_json(body: [["a", 100]])
          stub_request(:get, "http://localhost:1234/post_searches/rank?date=2026-11-08").to_return_json(body: [["b", 1]])

          travel_to(Time.zone.local(2026, 11, 8, 0, 59)) do
            assert_equal(["a"], PostSets::Post.new("").popular_tags.map(&:name))
          end

          travel_to(Time.zone.local(2026, 11, 8, 1, 0)) do
            assert_equal(["b"], PostSets::Post.new("").popular_tags.map(&:name))
          end
        end
      end

      context "a set for page 2" do
        should "return the second element" do
          @set = PostSets::Post.new("", 2, 1)
          assert_equal(@post2.id, @set.posts.first.id)
        end
      end

      context "a set for the 'a' tag query" do
        setup do
          @post4 = create(:post, tag_string: "a")
          @post5 = create(:post, tag_string: "a")
        end

        context "with no page" do
          setup do
            @set = PostSets::Post.new("a")
            ::Post.stubs(:records_per_page).returns(1)
          end

          should "return the first element" do
            assert_equal(@post5.id, @set.posts.first.id)
          end
        end

        context "for before the first element" do
          setup do
            @set = PostSets::Post.new("a", "b#{@post5.id}")
            ::Post.stubs(:records_per_page).returns(1)
          end

          should "return the second element" do
            assert_equal(@post4.id, @set.posts.first.id)
          end
        end

        context "for after the second element" do
          setup do
            @set = PostSets::Post.new("a", "a#{@post4.id}")
            @set.stubs(:records_per_page).returns(1)
          end

          should "return the first element" do
            assert_equal(@post5.id, @set.posts.first.id)
          end
        end
      end

      context "a set going to the 1,001st page" do
        setup do
          @set = PostSets::Post.new("a", 1_001)
        end

        should "fail" do
          assert_raises(PaginationExtension::PaginationError) do
            @set.posts
          end
        end
      end

      context "a set for the 'a b c d' tag query" do
        context "for a non-gold user" do
          should "fail" do
            @set = PostSets::Post.new("a b c d", user: create(:user))

            assert_raises(PostQuery::TagLimitError) do
              @set.posts
            end
          end
        end

        context "for a gold user" do
          should "pass" do
            @set = PostSets::Post.new("a b c d", user: create(:gold_user))

            assert_nothing_raised do
              @set.posts
            end
          end
        end
      end

      context "a set for the 'a' tag query" do
        setup do
          @set = PostSets::Post.new("a")
        end

        should "normalize its tag query" do
          assert_equal("a", @set.tag_string)
        end

        should "know the count" do
          assert_equal(1, @set.posts.total_count)
        end

        should "find the posts" do
          assert_equal(@post1.id, @set.posts.first.id)
        end

        context "that has a matching wiki page" do
          setup do
            @wiki_page = create(:wiki_page, title: "a")
          end

          should "find the wiki page" do
            assert_not_nil(@set.wiki_page)
            assert_equal(@wiki_page.id, @set.wiki_page.id)
          end
        end

        context "that has a matching artist" do
          should "find the artist" do
            set = PostSets::Post.new("bkub")
            artist = create(:artist, name: "bkub")

            assert_not_nil(set.artist)
            assert_equal(artist, set.artist)
          end
        end
      end

      context "a set for a banned artist" do
        setup do
          @artist = create(:artist, is_banned: true)
          @post = create(:post, tag_string: "#{@artist.name} 1girl")
        end

        should "hide the posts from regular users" do
          set = PostSets::Post.new(@artist.name, user: @user)

          assert_equal(true, set.banned_artist?)
          assert_equal(0, set.post_count)
          assert_equal([], set.sidebar_tags)
        end

        should "not hide the posts from approvers" do
          set = PostSets::Post.new(@artist.name, user: create(:approver))

          assert_equal(false, set.banned_artist?)
          assert_equal(1, set.post_count)
          assert_not_equal([], set.sidebar_tags)
        end

        should "use the policy to decide who can search for the artist" do
          ArtistPolicy.any_instance.stubs(:can_search_banned?).returns(true)
          set = PostSets::Post.new(@artist.name, user: @user)

          assert_equal(false, set.banned_artist?)
          assert_equal(1, set.post_count)
          assert_not_equal([], set.sidebar_tags)
        end
      end

      context "#per_page method" do
        should "take the limit from the params first, then the limit:<n> metatag, then the account settings" do
          set = PostSets::Post.new("a limit:23 b", 1, 42)
          assert_equal(42, set.per_page)

          set = PostSets::Post.new("a limit:23 b", 1, nil)
          assert_equal(23, set.per_page)

          set = PostSets::Post.new("a", 1, nil)
          assert_equal(CurrentUser.user.per_page, set.per_page)
        end

        should "not be more than 200, or 1000 in sitemaps" do
          assert_equal(200, PostSets::Post.new("a", 1, 5000).per_page)
          assert_equal(1000, PostSets::Post.new("a", 1, 5000, format: "sitemap").per_page)
        end
      end

      context "#sidebar_tags method" do
        should "list up to 100 of the most used tags in a wildcard search" do
          Tag.insert_all!((1..101).map { |i| { name: "wild_#{i}", post_count: i } }) # rubocop:disable Rails/SkipsModelValidations
          tags = PostSets::Post.new("wild_*").sidebar_tags

          assert_equal(100, tags.size)
          assert_equal("wild_101", tags.first.name)
        end

        should "list the artist, character, and copyright tags with the most posts first" do
          create(:artist_tag, name: "zun", post_count: 100)
          create(:artist_tag, name: "bkub", post_count: 200)
          create(:character_tag, name: "reimu", post_count: 100)
          create(:character_tag, name: "marisa", post_count: 200)
          create(:copyright_tag, name: "touhou", post_count: 100)
          create(:copyright_tag, name: "pop_team_epic", post_count: 200)
          create(:post, tag_string: "x zun reimu touhou")
          create(:post, tag_string: "x zun reimu touhou bkub marisa pop_team_epic")

          tags = PostSets::Post.new("x rating:q,s,g,e").sidebar_tags
          assert_equal(["bkub", "zun"], tags.select(&:artist?).map(&:name))
          assert_equal(["marisa", "reimu"], tags.select(&:character?).map(&:name))
          assert_equal(["pop_team_epic", "touhou"], tags.select(&:copyright?).map(&:name))
        end
      end

      context "#show_deleted? method" do
        should "depend on the user's settings and the search" do
          assert_equal(false, PostSets::Post.new("a", user: @user).show_deleted?)
          assert_equal(true, PostSets::Post.new("a status:any", user: @user).show_deleted?)
          assert_equal(true, PostSets::Post.new("a", user: create(:user, show_deleted_posts: true)).show_deleted?)
        end
      end
    end
  end
end
