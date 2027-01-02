require "test_helper"

class ArtistTest < ActiveSupport::TestCase
  def assert_artist_found(expected_name, source_url)
    artists = Artist.search({ url_matches: source_url }, current_user: User.anonymous).to_a

    assert_equal(1, artists.size)
    assert_equal(expected_name, artists.first.name, "Testing URL: #{source_url}")
  end

  def assert_artist_not_found(source_url)
    artists = Artist.search({ url_matches: source_url }, current_user: User.anonymous).to_a
    assert_equal(0, artists.size, "Testing URL: #{source_url}")
  end

  context "An artist" do
    setup do
      user = travel_to(1.month.ago) { create(:user) }
      CurrentUser.user = user
    end

    teardown do
      CurrentUser.user = nil
    end

    should "sort urls with Pixiv and Twitter first, then sites with extractors, then known sites, then unknown sites" do
      urls = %w[
        https://aaa.com/abc
        https://www.instagram.com/abc/
        https://ych.art/user/abc
        -https://www.pixiv.net/users/456
        https://skima.jp/profile?id=123
        https://bsky.app/profile/abc.bsky.social
        https://x.com/abc
        https://www.pixiv.net/users/123
      ]
      @artist = create(:artist, url_string: urls.join("\n"))

      assert_equal(%w[
        https://www.pixiv.net/users/123
        https://x.com/abc
        https://bsky.app/profile/abc.bsky.social
        https://skima.jp/profile?id=123
        https://www.instagram.com/abc/
        https://ych.art/user/abc
        https://aaa.com/abc
        -https://www.pixiv.net/users/456
      ], @artist.sorted_urls.map(&:to_s))
    end

    should "group urls by site name and put primary urls before secondary urls" do
      urls = %w[
        https://www.pixiv.net/fanbox/creator/51865721
        https://charge.fanbox.cc
        https://huajia.163.com/main/profile/1By7xWDr
        https://space.bilibili.com/346661111
        https://www.mihuashi.com/profiles/2139022
        https://www.mihuashi.com/users/ChargePro
        https://www.weibo.com/u/9164869844
        https://www.weibo.com/n/ChargePro
      ]
      @artist = create(:artist, url_string: urls.join("\n"))

      assert_equal(%w[
        https://space.bilibili.com/346661111
        https://charge.fanbox.cc
        https://www.pixiv.net/fanbox/creator/51865721
        https://huajia.163.com/main/profile/1By7xWDr
        https://www.mihuashi.com/users/ChargePro
        https://www.mihuashi.com/profiles/2139022
        https://www.weibo.com/n/ChargePro
        https://www.weibo.com/u/9164869844
      ], @artist.sorted_urls.map(&:to_s))
    end

    should "parse inactive urls" do
      @artist = create(:artist, name: "blah", url_string: "-http://monet.com")
      assert_equal(["-http://monet.com"], @artist.urls.map(&:to_s))
      assert_equal(false, @artist.urls[0].is_active?)
    end

    should "not allow duplicate active+inactive urls" do
      @artist = create(:artist, name: "blah", url_string: "-http://monet.com\nhttp://monet.com")
      assert_equal(1, @artist.urls.count)
      assert_equal(["-http://monet.com"], @artist.urls.map(&:to_s))
      assert_equal(false, @artist.urls[0].is_active?)
    end

    should_when_fixed "not allow duplicate Twitter urls that only differ in case (#5467)" do
      artist = create(:artist, url_string: "https://twitter.com/Imomoka_potato\nhttps://twitter.com/imomoka_potato")

      assert_equal(1, artist.urls.count)
    end

    should "allow deactivating a url" do
      @artist = create(:artist, name: "blah", url_string: "http://monet.com")
      @artist.update(url_string: "-http://monet.com")
      assert_equal(1, @artist.urls.count)
      assert_equal(false, @artist.urls[0].is_active?)
    end

    should "allow activating a url" do
      @artist = create(:artist, name: "blah", url_string: "-http://monet.com")
      @artist.update(url_string: "http://monet.com")
      assert_equal(1, @artist.urls.count)
      assert(@artist.urls[0].is_active?)
    end

    context "with a URL that was saved before it became invalid" do
      setup do
        @artist = create(:artist, name: "blah")
        @artist.urls.new(url: "http://example.co1").save!(validate: false)
        @artist.reload
      end

      should "allow deactivating the url" do
        assert_equal(true, @artist.update(url_string: "-http://example.co1"))
        assert_equal(["-http://example.co1"], @artist.reload.urls.map(&:to_s))
      end

      should "allow adding other urls" do
        assert_equal(true, @artist.update(url_string: "http://example.co1\nhttp://monet.com"))
        assert_equal(["http://example.co1", "http://monet.com"], @artist.reload.urls.map(&:to_s).sort)
      end

      should "not allow adding new invalid urls" do
        assert_equal(false, @artist.update(url_string: "http://example.co1\nhttp://example.co2"))
        assert_equal(["URL 'http://example.co2' is not a valid URL"], @artist.errors.full_messages)
      end
    end

    context "that has been banned" do
      setup do
        @artist = create(:artist, name: "aaa")
        @post = create(:post, tag_string: "aaa")
        @admin = create(:admin_user)
        @artist.ban!(@admin)
        perform_enqueued_jobs(only: ProcessBulkUpdateRequestJob)
        @post.reload
      end

      should "allow unbanning" do
        assert_equal(true, @artist.reload.is_banned?)
        assert_equal(true, @post.reload.is_banned?)
        assert_equal(true, @artist.versions.last.is_banned?)

        @artist.unban!(@admin)

        assert_equal(false, @artist.reload.is_banned?)
        assert_equal(false, @post.reload.is_banned?)
        assert_equal(false, @artist.versions.last.is_banned?)
        assert_equal("aaa", @post.tag_string)
        assert_equal(true, ModAction.artist_unban.exists?(subject: @artist))
      end

      should "ban the post" do
        assert(@post.is_banned?)
      end

      should "not delete the post" do
        assert_equal(false, @post.is_deleted?)
      end

      should "update the artist history" do
        assert_equal(true, @artist.reload.is_banned?)
        assert_equal(true, @artist.versions.last.is_banned?)
      end

      should "tag the posts" do
        assert_equal(true, @post.reload.is_banned?)
      end

      should "create a mod action" do
        assert_equal(true, ModAction.artist_ban.exists?(subject: @artist))
      end
    end

    should "resolve ambiguous urls" do
      create(:artist, name: "bob_ross", url_string: "http://artists.com/bobross/image.jpg")
      create(:artist, name: "bob", url_string: "http://artists.com/bob/image.jpg")

      assert_artist_found("bob", "http://artists.com/bob/test.jpg")
    end

    should "parse urls" do
      artist = create(:artist, name: "rembrandt", url_string: "http://rembrandt.com/test.jpg http://aaa.com")

      assert_equal(["http://aaa.com", "http://rembrandt.com/test.jpg"], artist.reload.urls.map(&:to_s).sort)
    end

    should "allow fixing invalid urls" do
      artist = build(:artist)
      artist.urls << build(:artist_url, url: "www.example.com")
      artist.save(validate: false)

      artist.update(url_string: "http://www.example.com")
      assert_equal(true, artist.valid?)
      assert_equal("http://www.example.com", artist.urls.map(&:to_s).join)
    end

    should "make sure old urls are deleted" do
      artist = create(:artist, name: "rembrandt", url_string: "http://rembrandt.com/test.jpg")
      artist.url_string = "http://not.rembrandt.com/test.jpg"
      artist.save
      artist.reload
      assert_equal(["http://not.rembrandt.com/test.jpg"], artist.urls.map(&:to_s).sort)
    end

    should "not delete urls that have not changed" do
      artist = create(:artist, name: "rembrandt", url_string: "http://rembrandt.com/test.jpg")
      old_url_ids = ArtistURL.order(:id).pluck(&:id)
      artist.url_string = "http://rembrandt.com/test.jpg"
      artist.save
      assert_equal(old_url_ids, ArtistURL.order(:id).pluck(&:id))
    end

    should "normalize urls before removing duplicates" do
      @artist = create(:artist, url_string: "https://X.com/o8q https://x.com/o8q")

      assert_equal(1, @artist.urls.count)
      assert_equal(["https://x.com/o8q"], @artist.urls.map(&:to_s))
    end

    should "ignore pixiv.net/ and pixiv.net/img/ url matches" do
      create(:artist, name: "yomosaka", url_string: "http://i2.pixiv.net/img18/img/evazion/14901720.png")
      create(:artist, name: "niwatazumi_bf", url_string: "http://i2.pixiv.net/img18/img/evazion/14901720_big_p0.png")
      assert_artist_not_found("https://www.pixiv.net/users/9948")
    end

    should "ignore /en/ pixiv url matches" do
      create(:artist, name: "vvv", url_string: "https://www.pixiv.net/en/users/32072927/artworks")
      create(:artist, name: "c01a", url_string: "https://www.pixiv.net/en/users/31744504")
      assert_artist_not_found("https://www.pixiv.net/en/users/85241178")
    end

    should "find matches by url" do
      create(:artist, name: "rembrandt", url_string: "http://rembrandt.com/x/test.jpg")
      create(:artist, name: "subway", url_string: "http://subway.com/x/test.jpg")
      create(:artist, name: "minko", url_string: "https://minko.com/x/test.jpg")

      assert_artist_found("rembrandt", "http://rembrandt.com/x/test.jpg")
      assert_artist_found("rembrandt", "http://rembrandt.com/x/another.jpg")
      assert_artist_not_found("http://nonexistent.com/test.jpg")
      assert_artist_found("minko", "https://minko.com/x/test.jpg")
      assert_artist_found("minko", "http://minko.com/x/test.jpg")
    end

    should "be case-insensitive to domains when finding matches by url" do
      a1 = create(:artist, name: "bkub", url_string: "http://BKUB.example.com")
      assert_artist_found(a1.name, "http://bkub.example.com")
    end

    should "not find duplicates" do
      create(:artist, name: "warhol", url_string: "http://warhol.com/x/a/image.jpg\nhttp://warhol.com/x/b/image.jpg")
      assert_artist_found("warhol", "http://warhol.com/x/test.jpg")
    end

    should "find the artist of a Twitter post by the username in the URL" do
      create(:artist, name: "hammer", url_string: "https://twitter.com/hamaororon")
      create(:artist, name: "other", url_string: "https://twitter.com/hamaoro")

      assert_artist_found("hammer", "https://twitter.com/hamaororon/status/684338785744637952")
    end

    should "warn about duplicates of each new url" do
      create(:artist, name: "warhol", url_string: "http://warhol.com/x/a/image.jpg")
      create(:artist, name: "rembrandt", url_string: "http://rembrandt.com/x/test.jpg")
      artist = Artist.new(name: "copycat", url_string: "http://warhol.com/x/test.jpg\nhttp://rembrandt.com/x/test.jpg\nhttp://unknown.com/a")

      assert_equal(true, artist.valid?)
      assert_equal(["Potential duplicate of [[warhol]] and [[rembrandt]]"], artist.warnings.full_messages)
    end

    should "not loop forever on urls starting with a slash" do
      artist = Artist.new(name: "slash", url_string: "/foo //bar")

      assert_equal(false, Timeout.timeout(10) { artist.valid? })
    end

    should "find duplicates by the prefixes of urls longer than an artist url can be" do
      create(:artist, name: "warhol", url_string: "http://warhol.com/x/a/image.jpg")
      artist = Artist.new(name: "copycat", url_string: "http://warhol.com/x/#{"a/" * 20_000}image.jpg http://warhol.com/x/#{"b" * 40_000}")

      assert_equal(false, Timeout.timeout(10) { artist.valid? })
      assert_equal(["Potential duplicate of [[warhol]]"], artist.warnings.full_messages)
    end

    should "only warn about the closest duplicate of a url with a double slash" do
      create(:artist, name: "alice", url_string: "http://example.com/x/a")
      create(:artist, name: "bob", url_string: "http://example.com/x/b")
      artist = build(:artist, name: "copycat", url_string: "http://example.com/x/a//ccc")

      assert_equal(true, artist.valid?)
      assert_equal(["Potential duplicate of [[alice]]"], artist.warnings.full_messages)
    end

    should "not return duplicates if too many artists found" do
      create_list(:artist, 5, url_string: "https://www.example.com")
      assert_artist_not_found("https://www.example.com/image.jpg")
    end

    should "ignore a URL that matches four artists, but not three" do
      create_list(:artist, 3, url_string: "https://www.example.com")
      assert_equal(3, Artist.search({ url_matches: "https://www.example.com/image.jpg" }, current_user: User.anonymous).count)

      create(:artist, url_string: "https://www.example.com")
      assert_artist_not_found("https://www.example.com/image.jpg")
    end

    should "not include duplicate urls" do
      artist = create(:artist, url_string: "http://foo.com http://foo.com")
      assert_equal(["http://foo.com"], artist.url_array)
    end

    should "hide deleted artists" do
      create(:artist, name: "warhol", url_string: "http://warhol.com/a/image.jpg", is_deleted: true)
      assert_artist_not_found("http://warhol.com/a/image.jpg")
    end

    context "when finding tumblr artists" do
      setup do
        create(:artist, name: "ilya_kuvshinov", url_string: "http://kuvshinov-ilya.tumblr.com")
        create(:artist, name: "j.k.", url_string: "https://jdotkdot5.tumblr.com")
      end

      should "find the artist" do
        assert_artist_found("ilya_kuvshinov", "http://kuvshinov-ilya.tumblr.com/post/168641755845")
        assert_artist_found("j.k.", "https://jdotkdot5.tumblr.com/post/168276640697")
      end

      should "return nothing for unknown tumblr artists" do
        assert_artist_not_found("https://peptosis.tumblr.com/post/168162082005")
      end
    end

    context "when finding fc2.com artists" do
      setup do
        create(:artist, name: "awa", url_string: "http://abk00.blog.fc2.com")
      end

      should "find the artist" do
        assert_artist_found("awa", "http://blog71.fc2.com/a/abk00/file/20080220194219.jpg")
        assert_artist_found("awa", "http://blog-imgs-71.fc2.com/a/b/k/abk00/20080220194219.jpg")
        assert_artist_found("awa", "http://abk00.blog71.fc2.com/file/20080220194219.jpg")
      end

      should "return nothing for an unknown artist" do
        assert_artist_not_found("http://blog71.fc2.com/a/nobody/file/20080220194219.jpg")
      end
    end

    context "during validation" do
      subject { build(:artist) }

      should_not allow_values(nil, "no").for(:is_deleted).with_message("must be true or false")

      context "of the name" do
        should normalize_attribute(:name).from("   foo").to("foo")
        should normalize_attribute(:name).from("foo   ").to("foo")
        should normalize_attribute(:name).from("foo\n").to("foo")
        should normalize_attribute(:name).from("Foo Bar").to("foo_bar")

        should_not allow_value("-blah").for(:name)
        should_not allow_value("_").for(:name)
        should_not allow_value("").for(:name)
        should_not allow_value("-foo").for(:name)
        should_not allow_value("user:foo").for(:name)
        should_not allow_value("foo,bar").for(:name)
        should_not allow_value("foo*bar").for(:name)
        should_not allow_value("foo(bar").for(:name)

        should "allow editing an artist with an invalid name when the name isn't changed" do
          artist = build(:artist, name: "foo(bar")
          artist.save!(validate: false)

          artist.update!(other_names: ["foo"])
          assert_equal(true, artist.valid?)
          assert_equal("foo(bar", artist.name)
          assert_equal(["foo"], artist.other_names)
        end
      end

      context "of other names" do
        should normalize_attribute(:other_names).from(["   foo"]).to(["foo"])
        should normalize_attribute(:other_names).from(["foo   "]).to(["foo"])
        should normalize_attribute(:other_names).from(["___foo"]).to(["___foo"])
        should normalize_attribute(:other_names).from(["foo___"]).to(["foo___"])
        should normalize_attribute(:other_names).from(["foo\n"]).to(["foo"])
        should normalize_attribute(:other_names).from(["foo bar"]).to(["foo_bar"])
        should normalize_attribute(:other_names).from(["foo   bar"]).to(["foo_bar"])
        should normalize_attribute(:other_names).from(["foo___bar"]).to(["foo___bar"])
        should normalize_attribute(:other_names).from([" _Foo Bar_ "]).to(["_Foo_Bar_"])
        should normalize_attribute(:other_names).from(["foo 1", "bar 2"]).to(["foo_1", "bar_2"])
        should normalize_attribute(:other_names).from(["foo", nil, "", " ", "bar"]).to(["foo", "bar"])
        should normalize_attribute(:other_names).from([nil, "", " "]).to([])
        should normalize_attribute(:other_names).from(["pokémon".unicode_normalize(:nfd)]).to(["pokémon".unicode_normalize(:nfkc)])
        should normalize_attribute(:other_names).from(["foo", "foo"]).to(["foo"])
        should normalize_attribute(:other_names).from(["🏳️‍🌈"]).to(["🏳️‍🌈"])

        should normalize_attribute(:other_names).from("foo foo").to(["foo"])
        should normalize_attribute(:other_names).from("foo bar").to(["foo", "bar"])
        should normalize_attribute(:other_names).from("_foo_ Bar").to(["_foo_", "Bar"])

        should_not allow_value(51.times.to_a.map(&:to_s)).for(:other_names)
        should allow_value(50.times.to_a.map(&:to_s)).for(:other_names)

        should_not allow_value(["x" * 81]).for(:other_names).with_message("can't have names more than 80 characters long")
        should allow_value(["x" * 80]).for(:other_names)
      end

      context "of the group name" do
        should normalize_attribute(:group_name).from("   ").to("")
        should normalize_attribute(:group_name).from(nil).to("")
        should normalize_attribute(:group_name).from("   foo").to("foo")
        should normalize_attribute(:group_name).from("foo   ").to("foo")
        should normalize_attribute(:group_name).from("___foo").to("___foo")
        should normalize_attribute(:group_name).from("foo___").to("foo___")
        should normalize_attribute(:group_name).from("foo\n").to("foo")
        should normalize_attribute(:group_name).from("foo bar").to("foo_bar")
        should normalize_attribute(:group_name).from("foo   bar").to("foo_bar")
        should normalize_attribute(:group_name).from("foo___bar").to("foo___bar")
        should normalize_attribute(:group_name).from(" _Foo Bar_ ").to("_Foo_Bar_")
        should normalize_attribute(:group_name).from("_foo_ Bar").to("_foo__Bar")
        should normalize_attribute(:group_name).from("pokémon".unicode_normalize(:nfd)).to("pokémon".unicode_normalize(:nfkc))
        should normalize_attribute(:group_name).from("🏳️‍🌈").to("🏳️‍🌈")

        should_not allow_value("x" * 81).for(:group_name)
        should allow_value("x" * 80).for(:group_name)
      end

      context "of the URLs" do
        should allow_value("https://example.com").for(:url_string).against(:"urls.url")
        should allow_value("http://example.com/#{"x" * 280}").for(:url_string).against(:"urls.url")
        should allow_value(150.times.map { |n| "https://example.com/#{n}" }.join(" ")).for(:url_string).against(:urls)

        should_not allow_value("blah").for(:url_string).with_message("'blah' is not a valid URL", against: :"urls.url")
        should_not allow_value("http://example.com/#{"x" * 300}").for(:url_string).with_message(/is too long \(maximum is 300 characters\)/, against: :"urls.url")
        should_not allow_value(151.times.map { |n| "https://example.com/#{n}" }.join(" ")).for(:url_string).with_message("can't have more than 150 URLs", against: :urls)
      end
    end

    should "search on its name should return results" do
      artist1 = create(:artist, name: "artist")
      artist2 = create(:artist, name: "bkub")

      assert_search_equals(artist1, name: "artist")
      assert_search_equals(artist1, name_like: "artist")
      assert_search_equals(artist1, any_name_matches: "artist")
      assert_search_equals(artist1, any_name_matches: "/art/")
    end

    should "search on other names should return matches" do
      artist = create(:artist, name: "artist", other_names_string: "aaa ccc_ddd")

      assert_search_equals([], any_other_name_like: "*artist*")
      assert_search_equals(artist, any_other_name_like: "*aaa*")
      assert_search_equals(artist, any_other_name_like: "*ccc_ddd*")
      assert_search_equals(artist, name: "artist")
      assert_search_equals(artist, any_name_matches: "aaa")
      assert_search_equals(artist, any_name_matches: "/a/")
    end

    should "search on group name and return matches" do
      cat_or_fish = create(:artist, name: "cat_or_fish")
      yuu = create(:artist, name: "yuu", group_name: "cat_or_fish")

      assert_search_equals(yuu, group_name: "cat_or_fish")
      assert_search_equals([yuu, cat_or_fish], any_name_matches: "cat_or_fish")
      assert_search_equals([yuu, cat_or_fish], any_name_matches: "/cat/")
    end

    should "find a group name typed with a space, underscore, or full-width space" do
      artist = create(:artist, group_name: "  山田\u3000組 ")

      assert_equal("山田_組", artist.group_name)
      assert_search_equals(artist, group_name: "山田 組")
      assert_search_equals(artist, group_name: "山田_組")
      assert_search_equals(artist, group_name: "山田\u3000組")
    end

    should "search case-insensitively on any_name_matches" do
      artist = create(:artist, name: "foo", other_names: ["BAR"])

      assert_search_equals(artist, any_name_matches: "FOO")
      assert_search_equals(artist, any_name_matches: "bar")
    end

    should "search on url and return matches" do
      bkub = create(:artist, name: "bkub", url_string: "http://bkub.com")

      assert_search_equals(bkub, url_matches: "bkub")
      assert_search_equals(bkub, url_matches: "*bkub*")
      assert_search_equals(bkub, url_matches: "/rifyu|bkub/")
      assert_search_equals(bkub, url_matches: "http://bkub.com/test.jpg")
      assert_search_equals(bkub, url_matches: "http://bkub.com/test.jpg https://www.pixiv.net/users/9948")
      assert_raises(Searchable::SearchError) { Artist.search({ url_matches: (1..10).map { "nomatch#{it}" }.push("bkub").join(" ") }, User.anonymous).load }
    end

    should "find Unicode and percent-encoded forms of the same URL" do
      artist = create(:artist, name: "alpha", url_string: "https://example.com/日本 https://example.com/%E3%81%82 https://日本.jp/a")
      other_artist = create(:artist, name: "beta", url_string: "https://example.com/beta https://日本.jp/b")

      # If a URL has no exact match, every artist with a URL on the same site is found.
      assert_search_equals([other_artist, artist], url_matches: "https://example.com/日")

      assert_search_equals(artist, url_matches: "https://example.com/日本")
      assert_search_equals(artist, url_matches: "https://example.com/%E6%97%A5%E6%9C%AC")
      assert_search_equals(artist, url_matches: "https://example.com/あ")
      assert_search_equals(artist, url_matches: "https://example.com/%E3%81%82")
      assert_search_equals(artist, url_matches: "https://日本.jp/a")
      assert_search_equals(artist, url_matches: "https://xn--wgv71a.jp/a")
      assert_search_equals(artist, any_name_or_url_matches: "https://example.com/%E6%97%A5%E6%9C%AC")
      assert_search_equals(artist, any_name_or_url_matches: "https://example.com/あ")
      assert_search_equals(artist, any_name_or_url_matches: "https://xn--wgv71a.jp/a")
    end

    should "not send requests to unknown sites when searching for URLs" do
      artgerm = create(:artist, name: "artgerm", url_string: "https://artgerm.com")
      Danbooru::Http.any_instance.expects(:request).never

      assert_search_equals(artgerm, url_matches: "https://artgerm.com/dc-comics-b")
      assert_search_equals(artgerm, any_name_or_url_matches: "https://artgerm.com/dc-comics-b")
      assert_search_equals(artgerm, url_matches: "https://href.li/?https://artgerm.com/dc-comics-b")
      assert_search_equals([], url_matches: "https://tooco.com.ar/6-of-diamonds-paradise-bird")
    end

    should "search on has_tag and return matches" do
      bkub = create(:artist, name: "bkub")
      none = create(:artist, name: "none")
      post = create(:post, tag_string: "bkub")

      assert_search_equals(bkub, has_tag: "true")
      assert_search_equals(none, has_tag: "false")
    end

    should "revert to prior versions" do
      user = create(:user)
      reverter = create(:user)
      artist = nil
      assert_difference("ArtistVersion.count") do
        artist = create(:artist, other_names: "yyy")
      end

      assert_difference("ArtistVersion.count") do
        artist.other_names = "xxx"
        travel(1.day) do
          artist.save
        end
      end

      first_version = ArtistVersion.first
      assert_equal(%w[yyy], first_version.other_names)
      artist.revert_to(first_version, attributes: %i[other_names])

      assert_equal(%w[yyy], artist.reload.other_names)
    end

    context "when creating" do
      should "create a new artist tag if one does not already exist" do
        create(:artist, name: "bkub")
        assert(Tag.exists?(name: "bkub", category: Tag.categories.artist))
      end

      should "change the tag to an artist tag if it was an empty gentag" do
        tag = create(:tag, name: "abc", category: Tag.categories.general, post_count: 0)
        create(:artist, name: "abc")

        assert_equal(Tag.categories.artist, tag.reload.category)
      end

      should "not allow creating artist entries for non-artist tags" do
        tag = create(:tag, name: "touhou", category: Tag.categories.copyright)
        artist = build(:artist, name: "touhou")

        assert(artist.invalid?)
        assert_match(/'touhou' is a copyright tag/, artist.errors.full_messages.join)
      end

      should "not allow creating artist entries for aliased tags" do
        create(:tag_alias, antecedent_name: "foo", consequent_name: "bar")
        artist = build(:artist, name: "foo")

        assert_equal(true, artist.invalid?)
        assert_match(/'foo' is aliased to 'bar'/, artist.errors.full_messages.join)
      end

      should "not allow creating artist entries for deprecated tags" do
        create(:tag, name: "orange", is_deprecated: true)
        artist = build(:artist, name: "orange")

        assert_equal(true, artist.invalid?)
        assert_match(/'orange' is an ambiguous tag/, artist.errors.full_messages.join)
      end
    end

    context "when renaming" do
      should "change the new tag to an artist tag if it was a gentag" do
        tag = create(:tag, name: "def", category: Tag.categories.general, post_count: 0)
        artist = create(:artist, name: "abc")
        artist.update(name: "def")

        assert_equal(Tag.categories.artist, tag.reload.category)
      end

      should "remove the new name from the other names" do
        artist = create(:artist)

        artist.update!(name: "artist1", other_names: ["artist1", "artist2"])
        assert_equal(["artist2"], artist.other_names)

        artist.update!(name: "Test Artist", other_names: ["test_artist", "artist2"])
        assert_equal(["artist2"], artist.other_names)
      end
    end

    context "when saving" do
      setup do
        @artist = create(:artist, url_string: "http://foo.com")
        @artist.stubs(:merge_version?).returns(false)
      end

      should "create a new version when an url is added" do
        assert_difference("ArtistVersion.count") do
          @artist.update(url_string: "http://foo.com http://bar.com")
          assert_equal(%w[http://bar.com http://foo.com], @artist.versions.last.urls)
        end
      end

      should "create a new version when an url is removed" do
        assert_difference("ArtistVersion.count") do
          @artist.update(url_string: "")
          assert_equal(%w[], @artist.versions.last.urls)
        end
      end

      should "create a new version when an url is marked inactive" do
        assert_difference("ArtistVersion.count") do
          @artist.update(url_string: "-http://foo.com")
          assert_equal(%w[-http://foo.com], @artist.versions.last.urls)
        end
      end

      should "not create a new version when nothing has changed" do
        assert_no_difference("ArtistVersion.count") do
          @artist.save
          assert_equal(%w[http://foo.com], @artist.versions.last.urls)
        end
      end

      should "not save invalid urls" do
        assert_no_difference("ArtistVersion.count") do
          @artist.update(url_string: "http://foo.com :42")

          assert_equal(%w[http://foo.com], @artist.versions.last.urls)
        end
      end
    end

    context "that is deleted" do
      should "preserve the url string" do
        @artist = create(:artist, is_deleted: true, url_string: "https://google.com")
        assert_equal(1, @artist.urls.count)
      end
    end

    context "#new_with_defaults" do
      should "fetch the defaults from the given tag" do
        source = "https://bsky.app/profile/mzmanjo.bsky.social/post/3l7sbtazthn23"
        create(:post, source: source, tag_string: "test_artist")
        artist = Artist.new_with_defaults(name: "test_artist")

        assert_equal("test_artist", artist.name)
        assert_equal("アンジョー mzmanjo", artist.other_names_string)
        assert_equal(%w[https://bsky.app/profile/mzmanjo.bsky.social https://bsky.app/profile/did:plc:4ix5icku4nehfgpkyhtrpto6], artist.urls.map(&:url))
      end

      should "not fetch the defaults from the given tag if the URLs are given" do
        create(:post, source: "https://bsky.app/profile/mzmanjo.bsky.social/post/3l7sbtazthn23", tag_string: "test_artist")
        artist = Artist.new_with_defaults(name: "test_artist", url_string: "https://artgerm.com")

        assert_equal("test_artist", artist.name)
        assert_equal("", artist.other_names_string)
        assert_equal(%w[https://artgerm.com], artist.urls.map(&:url))

        artist = Artist.new_with_defaults(name: "test_artist", url_string: "")

        assert_equal("", artist.other_names_string)
        assert_equal([], artist.urls.map(&:url))
      end

      should "not send requests to unknown sites" do
        create(:post, source: "https://artgerm.com/dc-comics-b", tag_string: "test_artist")
        Danbooru::Http.any_instance.expects(:request).never
        artist = Artist.new_with_defaults(name: "test_artist")

        assert_equal("test_artist", artist.name)
        assert_equal([], artist.urls.map(&:url))
      end
    end

    context "when setting other_names" do
      should "remove names that match the artist name exactly" do
        artist = create(:artist, name: "test_artist")

        artist.update!(other_names_string: "test_artist another_name")
        assert_equal(["another_name"], artist.other_names)
        assert_equal("another_name", artist.other_names_string)

        artist.update!(other_names: ["test_artist", "another_name", "third_name"])
        assert_equal(["another_name", "third_name"], artist.other_names)

        artist.update!(other_names: ["Test_Artist", "another_name"])
        assert_equal(["Test_Artist", "another_name"], artist.other_names)

        artist.update!(other_names_string: "test_artist different_name")
        assert_equal(["different_name"], artist.reload.other_names)

        artist.update!(other_names: %w[name name])
        assert_equal(["name"], artist.reload.other_names)
      end
    end
  end
end
