require "test_helper"

class ArtistsControllerTest < ActionDispatch::IntegrationTest
  def assert_artist_found(expected_artist, source_url = nil)
    if source_url
      get_auth artists_path(format: "json", search: { url_matches: source_url }), @user
    end

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal(1, json.size, "Testing URL: #{source_url}")
    assert_equal(expected_artist, json[0]["name"])
  end

  def assert_artist_not_found(source_url)
    get_auth artists_path(format: "json", search: { url_matches: source_url }), @user

    assert_response :success
    json = JSON.parse(response.body)
    assert_equal(0, json.size, "Testing URL: #{source_url}")
  end

  context "An artists controller" do
    setup do
      @admin = create(:admin_user)
      @user = create(:user)
      as(@user) do
        @artist = create(:artist)
        @masao = create(:artist, name: "masao", url_string: "http://www.pixiv.net/member.php?id=32777")
        @artgerm = create(:artist, name: "artgerm", url_string: "http://artgerm.deviantart.com/")
        @wiki = create(:wiki_page, title: "artgerm")
        @post = create(:post, tag_string: "masao")
      end
    end

    context "show action" do
      should "show the artist" do
        get artist_path(@masao.id)

        assert_response :success
        assert_select "#a-show a.heading", text: "masao"
      end

      should "return the artist as XML" do
        get artist_path(@masao.id), as: :xml

        assert_response :success
        assert_equal("masao", response.parsed_body.at_xpath("/artist/name").text)
      end

      should "get the show page for a negated tag" do
        @artist.update(name: "-aaa")
        get artist_path(@artist.id)
        assert_response :success
      end

      should "show deleted posts in the post preview if the user has deleted posts enabled" do
        post = create(:deleted_post, tag_string: "masao")

        get_auth artist_path(@masao.id), create(:user, show_deleted_posts: true)
        assert_select ".recent-posts .post-preview[data-id='#{post.id}']"
      end

      should "mark banned artists as noindex" do
        @artist = create(:artist, is_banned: true)
        get artist_path(@artist.id)

        assert_response 451
      end

      should "render for an invalid url" do
        artist = build(:artist, url_string: "https://.auone-net.jp/~hakueki/")
        artist.save(validate: false)
        get artist_path(artist.id)

        assert_response :success
        assert_equal("https://.auone-net.jp/~hakueki/", artist.urls.last.url)
      end

      should "say the search timed out when the search for the artist's posts times out" do
        artist = create(:artist, name: "bkub")
        artist.tag.update!(post_count: 1)
        PostQuery.any_instance.stubs(:paginated_posts).raises(ActiveRecord::QueryCanceled)
        get artist_path(artist)

        assert_response :success
        assert_select "#c-artists", text: /The search timed out/
      end

      should "redirect /artist/show to the artist" do
        get "/artist/show/#{@masao.id}"
        assert_redirected_to artist_path(@masao)

        get "/artist/show?name=masao"
        follow_redirect!
        assert_response :success
        assert_select "#artists-table tbody tr", count: 1
        assert_select "#artists-table a[href='#{artist_path(@masao)}']", text: "masao"
      end
    end

    context "new action" do
      should "render" do
        get_auth new_artist_path, @user

        assert_response :success
        assert_select "form[action='#{artists_path}'] input[name='artist[name]']"
        assert_select "form textarea[name='artist[url_string]']"
      end

      should "prefill the form with the given names and URLs" do
        get_auth new_artist_path(artist: { name: "stanley_artgerm_lau", other_names_string: "Stanley_Artgerm_Lau", url_string: "https://artgerm.com" }), @user

        assert_response :success
        assert_select "#artist_name[value=?]", "stanley_artgerm_lau"
        assert_select "#artist_other_names_string[value=?]", "Stanley_Artgerm_Lau"
        assert_select "#artist_url_string", text: "https://artgerm.com"
      end

      should "prefill the form from a post with the artist's tag" do
        create(:post, tag_string: "foo_bar", source: "https://twitter.com/alice")

        get_auth new_artist_path(artist: { name: "foo_bar" }), @user
        assert_response :success
        assert_select "#artist_name[value=?]", "foo_bar"
        assert_select "#artist_url_string", text: "https://x.com/alice"
      end
    end

    context "show_or_new action" do
      should "get the show_or_new page for an existing artist" do
        get_auth show_or_new_artists_path(name: "masao"), @user
        assert_redirected_to(@masao)
      end

      should "get the show_or_new page for a nonexisting artist" do
        get_auth show_or_new_artists_path(name: "nobody"), @user
        assert_response :success
        assert_select "#a-show", text: /nobody/i
      end

      should "redirect to the new artist page for a blank artist" do
        get_auth show_or_new_artists_path, @user
        assert_redirected_to new_artist_path

        get_auth show_or_new_artists_path(name: ""), @user
        assert_redirected_to new_artist_path
      end

      should "return 400 for a name that isn't a string" do
        get_auth show_or_new_artists_path(name: ["a"]), @user
        assert_response 400

        get_auth show_or_new_artists_path(name: { x: "a" }), @user
        assert_response 400
      end

      should "render for a HEAD request for a nonexisting artist" do
        head show_or_new_artists_path(name: "nobody")
        assert_response :success
      end
    end

    context "edit action" do
      should "render" do
        get_auth edit_artist_path(@artist.id), @user

        assert_response :success
        assert_select "input[name='artist[name]'][value='#{@artist.name}']"
      end

      should "render for an invalid url" do
        artist = build(:artist, url_string: "https://.auone-net.jp/~hakueki/")
        artist.save(validate: false)
        get_auth edit_artist_path(artist.id), @user

        assert_response :success
        assert_equal("https://.auone-net.jp/~hakueki/", artist.urls.last.url)
      end
    end

    context "the links in the navbar" do
      should "only let admins ban and unban artists" do
        get_auth artist_path(@artist), @user
        assert_response :success
        assert_select "#subnav-ban, #subnav-unban", count: 0

        get_auth artist_path(@artist), @admin
        assert_response :success
        assert_select "a#subnav-ban[data-method=put][href='#{ban_artist_path(@artist)}']"
        assert_select "#subnav-unban", count: 0

        @artist.ban!(@admin)
        get_auth artist_path(@artist), @admin
        assert_response :success
        assert_select "a#subnav-unban[data-method=put][href='#{unban_artist_path(@artist)}']"
        assert_select "#subnav-ban", count: 0
      end

      should "let users delete or undelete an artist while editing it" do
        get_auth edit_artist_path(@artist), @user
        assert_response :success
        assert_select "a#subnav-delete[data-method=delete][href='#{artist_path(@artist)}']"
        assert_select "#subnav-undelete", count: 0

        as(@user) { @artist.update!(is_deleted: true) }
        get_auth edit_artist_path(@artist), @user
        assert_response :success
        assert_select "a#subnav-undelete[data-params='artist[is_deleted]=false']"
        assert_select "#subnav-delete", count: 0
      end
    end

    context "ban action" do
      should "ban an artist" do
        perform_enqueued_jobs do
          put_auth ban_artist_path(@artist.id), @admin
        end

        assert_redirected_to(@artist)
        assert_equal(true, @artist.reload.is_banned?)
      end

      should "not allow non-admins to ban artists" do
        put_auth ban_artist_path(@artist.id), create(:moderator_user)
        assert_response 403
        assert_equal(false, @artist.reload.is_banned?)
      end

      should "ban the artist's posts" do
        admin = create(:admin_user)
        artist = create(:artist, name: "artist1")
        post1 = create(:post, tag_string: "artist1 aaa bbb ccc")
        post2 = create(:post, tag_string: "artist1")

        put_auth ban_artist_path(artist), admin

        assert_redirected_to(artist)
        assert_equal(true, artist.reload.is_banned?)
        assert_equal(true, post1.reload.is_banned?)
        assert_equal(true, post2.reload.is_banned?)
      end

      should "ban and unban deleted, pending, and explicit posts" do
        artist = create(:artist, name: "alpha")
        active = create(:post, tag_string: "alpha")
        deleted = create(:deleted_post, tag_string: "alpha")
        pending = create(:post, tag_string: "alpha", is_pending: true)
        explicit = create(:post, tag_string: "alpha", rating: "e")

        put_auth ban_artist_path(artist), @admin
        assert_redirected_to(artist)
        assert_equal([true, true, true, true], [active, deleted, pending, explicit].map { it.reload.is_banned? })

        put_auth unban_artist_path(artist), @admin
        assert_redirected_to(artist)
        assert_equal([false, false, false, false], [active, deleted, pending, explicit].map { it.reload.is_banned? })
        assert_equal(true, deleted.is_deleted?)
        assert_equal(true, pending.is_pending?)
      end
    end

    context "unban action" do
      should "unban an artist" do
        @artist.ban!(@admin)
        put_auth unban_artist_path(@artist.id), @admin

        assert_redirected_to(@artist)
        assert_equal(false, @artist.reload.is_banned?)
      end

      should "not allow non-admins to unban artists" do
        @artist.ban!(@admin)
        put_auth unban_artist_path(@artist.id), create(:moderator_user)

        assert_response 403
        assert_equal(true, @artist.reload.is_banned?)
      end
    end

    context "index action" do
      should "return 422 for true/false params that aren't true or false" do
        get artists_path, params: { search: { has_tag: "abc" }}, as: :json
        assert_response 422
        assert_equal("has_tag must be true or false", response.parsed_body["message"])

        get artists_path, params: { search: { id_present: "abc" }}, as: :json
        assert_response 422

        get artists_path, params: { search: { name_present: "abc" }}, as: :json
        assert_response 422
      end

      should "return 422 for name params that aren't strings" do
        get artists_path, params: { search: { any_name_matches: ["a"] }}, as: :json
        assert_response 422
        assert_equal("any_name_matches must be a string", response.parsed_body["message"])

        get artists_path, params: { search: { any_name_or_url_matches: ["a"] }}, as: :json
        assert_response 422

        get artists_path, params: { search: { any_other_name_like: ["a"] }}, as: :json
        assert_response 422
        assert_equal("any_other_name_like must be a string", response.parsed_body["message"])

        get artists_path, params: { search: { any_other_name_like: { a: "b" }}}, as: :json
        assert_response 422
      end

      should "return 422 for search params with the wrong type" do
        get artists_path, params: { search: { name_like: ["a"] }}, as: :json
        assert_response 422
        assert_equal("name_like must be a string", response.parsed_body["message"])

        get artists_path(format: :json, search: { name_lower_array: "a" })
        assert_response :success

        get artists_path, params: { search: { url_matches: { a: "x" }}}, as: :json
        assert_response 422
        assert_equal("url_matches must be a list of strings", response.parsed_body["message"])

        get artists_path, params: { search: { url_matches: [["a"]] }}, as: :json
        assert_response 422

        get artists_path, params: { search: { url_matches: ["a", "b"] }}, as: :json
        assert_response :success
      end

      should "return 422 for an invalid regex" do
        get artists_path(format: :json, search: { name_regex: "*x" })
        assert_response 422
        assert_match(/Invalid regular expression/, response.parsed_body["message"])
        assert_no_match(/SELECT/, response.parsed_body["message"])
      end

      should "return 422 for an invalid regex in a URL search" do
        create(:artist, name: "bob", url_string: "https://example.com/bob")

        get artists_path(format: :json, search: { url_matches: "/bob$/" })
        assert_equal(["bob"], response.parsed_body.pluck("name"))

        get artists_path(format: :json, search: { url_matches: "/(/" })
        assert_response 422
        assert_match(/Invalid regular expression/, response.parsed_body["message"])
      end

      should "list the artists" do
        get artists_path

        assert_response :success
        assert_select "#artist-#{@artist.id} a[href='#{artist_path(@artist)}']", text: @artist.name
      end

      should "get the sitemap" do
        get artists_path(format: :sitemap)
        assert_response :success
        assert_equal(Artist.count, response.parsed_body.css("urlset url loc").size)
      end

      context "when searching the index page" do
        setup do
          @deleted = create(:artist, is_deleted: true)
          @banned = create(:artist, is_banned: true)
        end

        should "order artists with the same update time by id" do
          Artist.update_all(updated_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations

          get artists_path(search: { id: Artist.ids.join(","), order: "updated_at" }, format: "json")
          assert_response :success
          assert_equal(Artist.ids.sort.reverse, response.parsed_body.pluck("id"))
        end

        should "find artists by name" do
          get artists_path(name: "masao", format: "json")
          assert_artist_found("masao")
        end

        should respond_to_search.with { [@banned, @deleted, @artgerm, @masao, @artist] }
        should respond_to_search(name: "masao").with { @masao }
        should respond_to_search(is_banned: "true").with { @banned }
        should respond_to_search(is_deleted: "true").with { @deleted }
        should respond_to_search(any_name_matches: "masao", order: "post_count").with { @masao }
        should respond_to_search(url_matches: "https://www.pixiv.net/users/32777 https://example.com/1234").with { @masao }
        should respond_to_search(any_name_matches: "mas*").with { @masao }
        should respond_to_search(url_matches: "https://www.pixiv.net/jump.php?bad").with { [] }
        should respond_to_search(url_matches: "https://www.pixiv.net/jump.php?bad https://www.pixiv.net/users/32777").with { @masao }
        should respond_to_search(url_matches: "https://lh3.googleusercontent.com/C6yBYozE1sXc9o_jsrh29_AYQ6ffCKO-fpooQ5nwuu7FSgQvdGtfSbcJVBUGSDi1VXE9TqYT2g=d").with { [] }
        should respond_to_search(url_matches: "https://t1.daumcdn.net/cfile/tistory/99A3CF4B5C2AFDF806").with { [] }

        should "find artists by a wildcard in their other names or group name" do
          as(@user) do
            @artist.update!(other_names: ["torino_aqua"])
            @artgerm.update!(group_name: "torino_circle")
          end

          get artists_path(search: { any_name_matches: "torino*" }, format: "json")
          assert_response :success
          assert_equal([@artgerm.id, @artist.id], response.parsed_body.pluck("id"))
        end

        should "combine a full URL with the other filters" do
          artist = create(:artist, name: "liv", url_string: "https://twitter.com/barbar")

          get artists_path(search: { url_matches: "https://twitter.com/barbar" }), as: :json
          assert_response :success
          assert_equal([artist.id], response.parsed_body.pluck("id"))

          get artists_path(search: { url_matches: "https://twitter.com/barbar", name: "nope" }), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)

          get artists_path(search: { any_name_or_url_matches: "https://twitter.com/barbar", name: "nope" }), as: :json
          assert_response :success
          assert_equal([], response.parsed_body)
        end

        should "order artists by post count" do
          create(:post, tag_string: "artgerm")
          create(:post, tag_string: "artgerm")

          get artists_path(search: { id: [@artist.id, @artgerm.id, @masao.id].join(","), order: "post_count" }, format: "json")
          assert_response :success
          assert_equal([@artgerm.id, @masao.id, @artist.id], response.parsed_body.pluck("id"))
        end

        should "not treat % and _ as wildcards in names and URLs" do
          percent = create(:artist, name: "100%", other_names: ["50%_off"], url_string: "https://example.com/?q=a_b%20c")
          create(:artist, name: "1000", other_names: ["50xxoff"], url_string: "https://example.com/?q=axb")

          get artists_path(format: :json, search: { any_name_matches: "100%" })
          assert_response :success
          assert_equal([percent.id], response.parsed_body.pluck("id"))

          get artists_path(format: :json, search: { any_name_matches: "50%_*" })
          assert_response :success
          assert_equal([percent.id], response.parsed_body.pluck("id"))

          get artists_path(format: :json, search: { url_matches: "%" })
          assert_response :success
          assert_equal([percent.id], response.parsed_body.pluck("id"))

          get artists_path(format: :json, search: { url_matches: "q=a_b" })
          assert_response :success
          assert_equal([percent.id], response.parsed_body.pluck("id"))
        end

        should respond_to_search(any_name_or_url_matches: "masao").with { @masao }
        should respond_to_search(any_name_or_url_matches: "https://www.pixiv.net/users/32777").with { @masao }
        should respond_to_search(any_name_or_url_matches: "https://www.pixiv.net/jump.php?bad").with { [] }
        should respond_to_search(order: "name").with { [@banned, @deleted, @artgerm, @masao, @artist].sort_by(&:name) }

        context "ignoring whitespace" do
          should respond_to_search(url_matches: " https://www.pixiv.net/users/32777 ").with { @masao }
        end

        context "using includes" do
          should respond_to_search(has_wiki_page: "true").with { @artgerm }
          should respond_to_search(has_wiki_page: "false").with { [@banned, @deleted, @masao, @artist] }
          should respond_to_search(has_tag: "true").with { @masao }
          should respond_to_search(has_tag: "false").with { [@banned, @deleted, @artgerm, @artist] }
          should respond_to_search(has_urls: "true").with { [@artgerm, @masao] }
          should respond_to_search(has_urls: "false").with { [@banned, @deleted, @artist] }
          should respond_to_search(urls: { url: "https://www.pixiv.net/users/32777" }).with { @masao }
        end

        context "using url_count" do
          should respond_to_search(url_count: "0").with { [@banned, @deleted, @artist] }
          should respond_to_search(url_count: "1").with { [@artgerm, @masao] }
          should respond_to_search(url_count: ">0").with { [@artgerm, @masao] }

          should "return an error for an array or hash in url_count" do
            get artists_path(format: :json, search: { url_count: ["1"] })
            assert_response 422

            get artists_path(format: :json, search: { url_count: { x: "1" }})
            assert_response 422
          end

          should "sort artists by post count when searching by number of URLs" do
            popular = create(:artist, name: "popular", url_string: "https://a.example.com\nhttps://b.example.com")
            unpopular = create(:artist, name: "unpopular", url_string: "https://c.example.com\nhttps://d.example.com")
            create(:artist, name: "one_url", url_string: "https://e.example.com")
            Tag.find_by!(name: "popular").update!(post_count: 100)
            Tag.find_by!(name: "one_url").update!(post_count: 200)

            get artists_path(format: :json, search: { url_count: 2, order: "post_count" })
            assert_response :success
            assert_equal([popular.id, unpopular.id], response.parsed_body.pluck("id"))
          end

          should "combine with name and URL filters when sorting by post count" do
            artist = create(:artist, name: "abc", url_string: "https://x.com/foo")
            create(:artist, name: "abd", url_string: "https://x.com/foo\nhttps://abd.example.com")
            create(:artist, name: "xyz", url_string: "https://x.com/foo")
            create(:artist, name: "abe", url_string: "https://x.com/bar")

            get artists_path(format: :json, search: { url_count: 1, order: "post_count", any_name_matches: "a*", url_matches: "https://x.com/foo" })

            assert_response :success
            assert_equal([artist.id], response.parsed_body.pluck("id"))
          end
        end
      end

      should "show each artist's group and other names" do
        as(@user) { @masao.update!(group_name: "circle", other_names: ["正男"]) }
        get artists_path

        assert_response :success
        assert_select "#artist-#{@masao.id} .name-column", text: /group: circle/
        assert_select "#artist-#{@masao.id} .other-names-column a[href=?]", artists_path(search: { any_name_matches: "正男" }), text: "正男"
      end

      should "mark deleted artists" do
        as(@user) { @artist.update!(is_deleted: true) }
        get artists_path

        assert_response :success
        assert_select "#artist-#{@artist.id} .status-column a", text: "Deleted"
        assert_select "#artist-#{@masao.id} .status-column a", count: 0
      end

      should "hide a banned artist's other names and status from anonymous users" do
        as(@user) { @artist.update!(is_banned: true, other_names: ["secret_name"]) }

        get artists_path
        assert_response :success
        assert_select "#artist-#{@artist.id}", text: /secret_name|Banned/, count: 0

        get_auth artists_path, @user
        assert_response :success
        assert_select "#artist-#{@artist.id} .other-names-column a", text: "secret_name"
        assert_select "#artist-#{@artist.id} .status-column a", text: "Banned"
      end

      should "tell crawlers not to index searches" do
        get artists_path
        assert_select "meta[name=robots][content=noindex]", count: 0

        get artists_path(search: { name: "masao" })
        assert_select "meta[name=robots][content=noindex]"
      end

      should "redirect a quick search for an artist's exact name to the artist" do
        get artists_path(search: { any_name_or_url_matches: "Masao" }, redirect: true)
        assert_redirected_to artist_path(@masao)
      end

      should "not redirect a quick search that only matches the artist by URL" do
        get artists_path(search: { any_name_or_url_matches: "https://www.pixiv.net/users/32777" }, redirect: true)

        assert_response :success
        assert_select "#artist-#{@masao.id}"
      end

      should "redirect other searches with one result to the artist" do
        get artists_path(search: { url_matches: "https://www.pixiv.net/users/32777" }, redirect: true)
        assert_redirected_to artist_path(@masao)
      end

      should "let logged-in users search faster than anonymous users" do
        get artists_path
        assert_rate_limit("artists:index", per_minute: 60, burst: 30)

        get_auth artists_path, @user
        assert_rate_limit("artists:index", per_minute: 120, burst: 40)
      end

      should "return the same artists in every format for page=a<id> and page=b<id>" do
        artists = create_list(:artist, 5)

        get artists_path(page: "a#{artists[0].id}", limit: 2)
        assert_response :success
        assert_equal(["artist-#{artists[2].id}", "artist-#{artists[1].id}"], response.parsed_body.css("tbody tr").pluck("id"))

        get artists_path(page: "a#{artists[0].id}", limit: 2, format: :json)
        assert_equal([artists[2].id, artists[1].id], response.parsed_body.pluck("id"))

        get artists_path(page: "b#{artists[4].id}", limit: 2)
        assert_response :success
        assert_equal(["artist-#{artists[3].id}", "artist-#{artists[2].id}"], response.parsed_body.css("tbody tr").pluck("id"))

        get artists_path(page: "b#{artists[4].id}", limit: 2, format: :json)
        assert_equal([artists[3].id, artists[2].id], response.parsed_body.pluck("id"))
      end
    end

    context "create action" do
      should "return an error for a missing name" do
        assert_no_difference("Artist.count") do
          post_auth artists_path, @user, params: { artist: { group_name: "xxx" }}, as: :json
        end

        assert_response 422
      end

      should "not overflow the session cookie when warning about many duplicate artists" do
        urls = 10.times.map { |i| "https://www.pixiv.net/users/#{i}" }
        urls.product([1, 2, 3]).each { |url, n| create(:artist, name: "artist#{n}_#{url.split("/").last}_#{"a" * 150}", url_string: url) }
        post_auth artists_path, @user, params: { artist: { name: "test", url_string: urls.join("\n") }}

        assert_response :redirect
      end

      should "create an artist" do
        assert_difference("Artist.count", 1) do
          post_auth artists_path, @user, params: { artist: { name: "test" }}
          assert_response :redirect
          assert_equal("test", Artist.last.name)
        end
      end

      should "warn about duplicate artists" do
        create(:artist, name: "artist1", url_string: "https://www.pixiv.net/users/1234")
        post_auth artists_path, @user, params: { artist: { name: "artist2", url_string: "https://www.pixiv.net/users/1234" }}

        assert_response :redirect
        assert_equal("artist2", Artist.last.name)
        assert_equal("Potential duplicate of [[artist1]]", flash[:notice])
      end

      should "not allow banned users to create artists" do
        assert_no_difference("Artist.count") do
          post_auth artists_path, create(:banned_user), params: { artist: { name: "test" }}
          assert_response 403
        end
      end

      should "keep every field in the form when the name is invalid" do
        post_auth artists_path, create(:user), params: { artist: { name: "a*b", group_name: "circle", other_names_string: "foo bar", url_string: "https://www.example.com/a\nhttps://www.example.com/b" }}

        assert_response :success
        assert_equal(false, Artist.exists?(name: "a*b"))
        assert_select "input[name='artist[name]'][value='a*b']"
        assert_select "input[name='artist[group_name]'][value=circle]"
        assert_select "input[name='artist[other_names_string]'][value='foo bar']"
        assert_select "textarea[name='artist[url_string]']", text: "https://www.example.com/a\nhttps://www.example.com/b"
      end
    end

    context "destroy action" do
      should "delete an artist" do
        delete_auth artist_path(@artist.id), create(:builder_user)
        assert_redirected_to(artist_path(@artist.id))
        assert_equal(true, @artist.reload.is_deleted)
      end

      should "only allow admins to delete banned artists" do
        as(@admin) { @artist.update!(is_banned: true) }

        delete_auth artist_path(@artist), create(:moderator_user)
        assert_response 403
        assert_equal(false, @artist.reload.is_deleted)

        delete_auth artist_path(@artist), @admin
        assert_redirected_to @artist
        assert_equal(true, @artist.reload.is_deleted)
      end
    end

    context "update action" do
      should "not overflow the session cookie when adding a very long URL" do
        put_auth artist_path(@artist.id), @user, params: { artist: { url_string: "https://example.com/#{"a" * 3000}" }}
        assert_response :success
      end

      should "undelete an artist" do
        put_auth artist_path(@artist.id), create(:builder_user), params: { artist: { is_deleted: false }}
        assert_redirected_to(artist_path(@artist.id))
        assert_equal(false, @artist.reload.is_deleted)
      end

      should "undelete an artist when is_deleted is the string false in the API" do
        artist = create(:artist, is_deleted: true)
        put_auth artist_path(artist, format: :json), create(:user), params: { artist: { is_deleted: "false" }}

        assert_response 204
        assert_equal(false, artist.reload.is_deleted)
      end

      should "warn about duplicate artists" do
        @artist1 = create(:artist, name: "artist1", url_string: "https://www.pixiv.net/users/1234")
        @artist2 = create(:artist, name: "artist2")
        put_auth artist_path(@artist2), @user, params: { artist: { url_string: "https://www.pixiv.net/users/1234" }}

        assert_redirected_to @artist2
        assert_equal("Potential duplicate of [[artist1]]", flash[:notice])
      end

      should "not allow banned users to update artists" do
        put_auth artist_path(@artist), create(:banned_user), params: { artist: { group_name: "xyz" }}

        assert_response 403
        assert_equal("", @artist.reload.group_name)
      end

      should "rate limit edits by level and experience" do
        put_auth artist_path(@artist), create(:builder_user), params: { artist: { group_name: "aaa" }}
        assert_rate_limit("artists:write", per_minute: 12, burst: 80)

        put_auth artist_path(@artist), @user, params: { artist: { group_name: "bbb" }}
        assert_rate_limit("artists:write", per_minute: 2.0 / 3, burst: 10)

        travel(25.hours)
        put_auth artist_path(@artist), @user, params: { artist: { group_name: "ccc" }}
        assert_rate_limit("artists:write", per_minute: 2, burst: 30)
      end

      should "not change the artist's URLs when the edit is invalid" do
        artist = as(@user) { create(:artist, name: "bob", url_string: "https://x.com/one") }

        put_auth artist_path(artist, format: :json), @user, params: { artist: { url_string: "https://x.com/three", group_name: "x" * 90 }}
        assert_response 422
        assert_equal(["https://x.com/one"], Artist.find(artist.id).url_array)

        put_auth artist_path(artist, format: :json), @user, params: { artist: { url_string: "https://x.com/three" }}
        assert_response 204
        assert_equal(["https://x.com/three"], Artist.find(artist.id).url_array)
      end

      should "save a new version when a URL is only marked as dead" do
        artist = as(@user) { create(:artist, name: "bob", url_string: "https://x.com/one") }

        put_auth artist_path(artist, format: :json), create(:builder_user), params: { artist: { url_string: "-https://x.com/one" }}
        assert_response 204

        get artist_versions_path(format: :json, search: { artist_id: artist.id })
        assert_equal([["-https://x.com/one"], ["https://x.com/one"]], response.parsed_body.pluck("urls"))
      end

      should "show every error and the duplicate artist warning on the form" do
        as(@user) { create(:artist, name: "artist1", url_string: "https://www.example.com/artist1") }
        artist = as(@user) { create(:artist, name: "artist2") }
        put_auth artist_path(artist), @user, params: { artist: { group_name: "a" * 81, other_names_string: "b" * 81, url_string: "https://www.example.com/artist1" }}

        assert_response :success
        assert_select "form.edit_artist", text: /Group name is too long/
        assert_select "form.edit_artist", text: /Other names can't have names more than 80 characters long/
        assert_select "form.edit_artist", text: /Potential duplicate of artist1/
        assert_equal("", artist.reload.group_name)
      end

      should "save an artist's group, names, and URLs as empty and still show its pages" do
        artist = as(@user) { create(:artist, name: "foo", group_name: "bar", other_names: ["baz"], url_string: "https://www.example.com/foo") }
        put_auth artist_path(artist, format: :json), @user, params: { artist: { group_name: nil, other_names: nil, url_string: nil }}, as: :json

        assert_response :success
        assert_equal("", artist.reload.group_name)
        assert_equal([], artist.other_names)
        assert_equal([], artist.urls)

        get artist_path(artist)
        assert_response :success

        get artist_path(artist, format: :json)
        assert_response :success

        get edit_artist_path(artist)
        assert_response :success

        get artist_versions_path(search: { artist_id: artist.id })
        assert_response :success
      end

      should "keep the URLs as they were typed after an error, without changing the saved URLs" do
        artist = create(:artist, name: "foo", url_string: "https://www.pixiv.net/users/1234\nhttps://x.com/foo")
        url_string = "https://www.pixiv.net/users/1234\n-https://foo.tumblr.com\nhttps://example.com/#{"a" * 300}"

        put_auth artist_path(artist), create(:user), params: { artist: { url_string: url_string }}

        assert_response :success
        assert_select ".notice-error", text: /is too long/
        assert_equal(url_string, css_select("textarea[name='artist[url_string]']").text.delete_prefix("\n"))
        assert_equal(["https://www.pixiv.net/users/1234", "https://x.com/foo"], artist.reload.urls.map(&:url).sort)
      end
    end

    context "for a banned artist" do
      setup do
        @banned = as(@admin) { create(:artist, name: "banned", is_banned: true) }
      end

      should "only allow admins to rename it" do
        put_auth artist_path(@banned), create(:moderator_user), params: { artist: { name: "renamed" }}
        assert_response 403
        assert_equal("banned", @banned.reload.name)

        put_auth artist_path(@banned), @admin, params: { artist: { name: "renamed" }}
        assert_redirected_to @banned
        assert_equal("renamed", @banned.reload.name)
      end

      should "only allow admins to undelete it" do
        as(@admin) { @banned.update!(is_deleted: true) }

        put_auth artist_path(@banned), create(:moderator_user), params: { artist: { is_deleted: false }}
        assert_response 403
        assert_equal(true, @banned.reload.is_deleted)

        put_auth artist_path(@banned), @admin, params: { artist: { is_deleted: false }}
        assert_redirected_to @banned
        assert_equal(false, @banned.reload.is_deleted)
      end

      should "allow members to edit the other fields" do
        get_auth edit_artist_path(@banned), @user
        assert_response :success
        assert_select "input[name='artist[name]'][disabled]"

        put_auth artist_path(@banned), @user, params: { artist: { group_name: "group" }}
        assert_redirected_to @banned
        assert_equal("group", @banned.reload.group_name)
      end

      should "only revert the name and deleted status for admins" do
        version = @banned.versions.first
        as(@admin) { travel(2.hours) { @banned.update!(name: "renamed", group_name: "group", is_deleted: true) } }

        put_auth revert_artist_path(@banned), @user, params: { version_id: version.id }
        assert_redirected_to @banned
        assert_equal(["renamed", "", true], [@banned.reload.name, @banned.group_name, @banned.is_deleted])

        put_auth revert_artist_path(@banned), @admin, params: { version_id: version.id }
        assert_redirected_to @banned
        assert_equal(["banned", false], [@banned.reload.name, @banned.is_deleted])
      end
    end

    context "revert action" do
      should "restore the artist to the given version" do
        as(@user) do
          @artist.update(name: "xyz")
          travel(2.hours) { @artist.update(name: "abc") }
        end
        version = @artist.versions.first
        put_auth revert_artist_path(@artist.id), @user, params: { version_id: version.id }

        assert_redirected_to @artist
        assert_equal("xyz", @artist.reload.name)
      end

      should "not allow reverting to a previous version of another artist" do
        @artist2 = as(@user) { create(:artist) }
        put_auth revert_artist_path(@artist.id), @user, params: { version_id: @artist2.versions.first.id }
        assert_response 404
        assert_not_equal(@artist.reload.name, @artist2.name)
      end

      should "show an error if the old name is taken" do
        version = @artist.versions.first
        as(@user) { travel(2.hours) { @artist.update!(name: "new_name", url_string: "https://www.example.com") } }
        as(@user) { create(:artist, name: version.name) }

        put_auth revert_artist_path(@artist.id), @user, params: { version_id: version.id }
        assert_response :success
        assert_match(/Name has already been taken/, response.body)
        assert_equal("new_name", @artist.reload.name)
        assert_equal(["https://www.example.com"], @artist.url_array)
      end

      should "return 400 for a version_id param that is an array or hash" do
        put_auth revert_artist_path(@artist), @user, params: { version_id: [@artist.versions.first.id] }
        assert_response 400

        put_auth revert_artist_path(@artist), @user, params: { version_id: { a: @artist.versions.first.id }}
        assert_response 400
      end

      should "restore the URLs, dead URLs, order of the other names, group, and deleted status" do
        vandal = create(:user)
        artist = as(@user) { create(:artist, name: "foo", url_string: "https://a.com/1 -https://b.com/2", other_names: %w[x y], group_name: "grp") }
        travel(2.hours)
        as(vandal) { artist.update!(url_string: "https://a.com/1 https://b.com/2", other_names: %w[y x], group_name: "vandal") }
        travel(2.hours)
        as(@user) { artist.update!(is_deleted: true) }
        travel(2.hours)

        put_auth revert_artist_path(artist), @user, params: { version_id: artist.versions.first.id }

        assert_redirected_to artist
        artist = Artist.find(artist.id)
        assert_equal(["-https://b.com/2", "https://a.com/1"], artist.url_array)
        assert_equal(%w[x y], artist.other_names)
        assert_equal("grp", artist.group_name)
        assert_equal(false, artist.is_deleted)

        version = artist.versions.last
        assert_equal(4, artist.versions.size)
        assert_equal(["-https://b.com/2", "https://a.com/1"], version.urls)
        assert_equal(%w[x y], version.other_names)
        assert_equal(["grp", false], [version.group_name, version.is_deleted])
      end
    end

    context "when finding an artist" do
      should "find nothing for unknown URLs" do
        assert_artist_not_found("http://www.example.com")
      end

      should "fail for nonexisting illust ids" do
        assert_artist_not_found("http://www.pixiv.net/member_illust.php?mode=medium&illust_id=herpderp")
      end

      should "fail for malformed urls" do
        assert_artist_not_found("http://www.pixiv.net/wharrgarbl")
      end

      should "find the artist for a post URL" do
        artist = create(:artist, url_string: "https://bsky.app/profile/did:plc:4ix5icku4nehfgpkyhtrpto6")
        assert_artist_found(artist.name, "https://bsky.app/profile/mzmanjo.bsky.social/post/3l7sbtazthn23")
      end

      should "find an artist with an inactive artist URL" do
        @artist = create(:artist, url_string: "-https://www.pixiv.net/users/1843825")
        assert_artist_found(@artist.name, "https://www.pixiv.net/users/1843825")
      end

      should "find the artist when given a profile URL" do
        assert_artist_found(create(:artist, url_string: "http://www.tinami.com/creator/profile/10262").name, "http://www.tinami.com/creator/profile/10262")
        assert_artist_found(create(:artist, url_string: "https://seiga.nicovideo.jp/user/illust/14767435").name, "https://seiga.nicovideo.jp/user/illust/14767435")
        assert_artist_found(create(:artist, url_string: "https://fantia.jp/fanclubs/15340").name, "https://fantia.jp/fanclubs/15340")
      end

      should "not find an artist with a general link to a file host by someone else's file" do
        create(:artist, url_string: "https://www.dropbox.com/sh")
        get artists_path(search: { url_matches: "https://www.dropbox.com/sh/gz9okupqycr2vj2/GHt_oHDKsR" }), as: :json

        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "find a Dotpict artist by a work URL on the user's subdomain" do
        artist = create(:artist, url_string: "https://dotpict.net/users/1158591")
        get artists_path(format: :json, search: { url_matches: "https://jumpanaatta.dotpict.net/works/5356301" })

        assert_response :success
        assert_equal([artist.id], response.parsed_body.pluck("id"))
      end
    end
  end
end
