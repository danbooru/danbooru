require "test_helper"

class WikiPagesControllerTest < ActionDispatch::IntegrationTest
  context "The wiki pages controller" do
    setup do
      @user = create(:user)
      @mod = create(:moderator_user)
    end

    context "index action" do
      setup do
        as(@user) do
          @post = create(:post)
          @tagme = create(:wiki_page, title: "tagme")
          @deleted = create(:wiki_page, title: "deleted", is_deleted: true)
          @vocaloid = create(:wiki_page, title: "vocaloid")
          @miku = create(:wiki_page, title: "hatsune_miku", other_names: ["初音ミク"], body: "miku is a [[vocaloid]]\n* !post ##{@post.id}")
          @picasso = create(:wiki_page, title: "picasso")
          create(:artist, name: "picasso", is_banned: true)
          create(:character_tag, name: "hatsune_miku")
        end
      end

      should "return 422 for true/false params that aren't true or false" do
        get wiki_pages_path, params: { search: { other_names_present: "abc" }}, as: :json
        assert_response 422
        assert_equal("other_names_present must be true or false", response.parsed_body["message"])

        get wiki_pages_path, params: { search: { has_embedded_media: "abc" }}, as: :json
        assert_response 422

        get wiki_pages_path, params: { search: { hide_deleted: "abc" }}, as: :json
        assert_response 422
      end

      should "list the wiki pages" do
        get wiki_pages_path

        assert_response :success
        assert_select "a[href='#{wiki_page_path(@miku)}']", text: "hatsune miku"
      end

      should "return 422 for search params with the wrong type" do
        get wiki_pages_path, params: { search: { title_or_body_matches: ["a", "b"] }}, as: :json
        assert_response 422
        assert_equal("title_or_body_matches must be a string", response.parsed_body["message"])

        get wiki_pages_path, params: { search: { title_or_body_matches: { a: "b" }}}, as: :json
        assert_response 422

        get wiki_pages_path, params: { search: { embedded_post_id: { a: "1" }}}, as: :json
        assert_response 422
        assert_equal("embedded_post_id must be an integer", response.parsed_body["message"])

        get wiki_pages_path, params: { search: { embedded_media_asset_id: { a: "1" }}}, as: :json
        assert_response 422
        assert_equal("embedded_media_asset_id must be an integer", response.parsed_body["message"])
      end

      should "render for a sitemap" do
        get wiki_pages_path(format: :sitemap)
        assert_response :success
        assert_equal(WikiPage.count, response.parsed_body.css("urlset url loc").size)
      end

      should "link to pages with a numeric title by title instead of ID in the sitemap" do
        as(@user) { create(:wiki_page, title: "1234") }

        get wiki_pages_path(format: :sitemap)
        assert_response :success
        paths = response.parsed_body.css("loc").map { |loc| URI(loc.text).path }
        assert_includes(paths, "/wiki_pages/vocaloid")
        assert_includes(paths, "/wiki_pages/~1234")
        assert_not_includes(paths, "/wiki_pages/1234")
      end

      should "render for a JSON response" do
        get wiki_pages_path(format: :json)

        assert_response :success
        assert_equal("application/json", response.media_type)
      end

      should "return an error for list params with too many items" do
        names = (1..(Searchable::MAX_SEARCH_LIST_ITEMS + 1)).map { "name#{it}" }

        get wiki_pages_path(format: :json, search: { other_names_match: names })
        assert_response 422

        get wiki_pages_path(format: :json, search: { other_names_include_any: names.join(" ") })
        assert_response 422

        get wiki_pages_path(format: :json, search: { other_names_include_any: names.take(Searchable::MAX_SEARCH_LIST_ITEMS).join(" ") })
        assert_response :success
      end

      should "redirect the legacy title param to the show page" do
        get wiki_pages_path(title: "tagme")
        assert_redirected_to wiki_pages_path(search: { title_normalize: "tagme" }, redirect: true)
      end

      should "follow the quick search link to the show page" do
        get wiki_pages_path(redirect: true, search: { title_normalize: "tagme" })
        assert_redirected_to wiki_page_path(@tagme)

        follow_redirect!
        assert_response :success
      end

      should "not redirect a quick search with a wildcard that matches one page" do
        get wiki_pages_path(redirect: true, search: { title_normalize: "tagm*" })

        assert_response :success
        assert_select "tbody a[href='#{wiki_page_path(@tagme)}']"
      end

      should "return 400 for a variant param that's a hash" do
        get wiki_pages_path(redirect: true, search: { title_normalize: "tagme" }, variant: { x: "y" })
        assert_response 400
      end

      should respond_to_search.with { [@picasso, @miku, @vocaloid, @deleted, @tagme] }
      should respond_to_search(title: "tagme").with { @tagme }
      should respond_to_search(title: "tagme", order: "post_count").with { @tagme }
      should respond_to_search(order: "title").with { [@deleted, @miku, @picasso, @tagme, @vocaloid] }
      should respond_to_search(title_normalize: "TAGME  ").with { @tagme }

      should "sort wiki pages with the same post count by title" do
        as(@user) do
          create(:wiki_page, title: "tie_delta")
          create(:wiki_page, title: "tie_zeta")
          create(:wiki_page, title: "tie_alpha")
          create(:wiki_page, title: "tie_echo")
          create(:wiki_page, title: "tie_beta")
        end

        get wiki_pages_path, params: { search: { title_ilike: "tie_*", order: "post_count" }}, as: :json
        assert_response :success
        assert_equal(%w[tie_alpha tie_beta tie_delta tie_echo tie_zeta], response.parsed_body.pluck("title"))
      end

      should "sort wiki pages by the tag's post count, with missing tags last" do
        create(:tag, name: "tagme", post_count: 10)
        create(:tag, name: "vocaloid", post_count: 20)

        get wiki_pages_path, params: { search: { title_comma: "deleted,tagme,vocaloid", order: "post_count" }}, as: :json
        assert_response :success
        assert_equal(%w[vocaloid tagme deleted], response.parsed_body.pluck("title"))
      end

      should respond_to_search(hide_deleted: "true").with { [@picasso, @miku, @vocaloid, @tagme] }
      should respond_to_search(linked_to: "vocaloid").with { @miku }

      should "include links to a section of the page when searching by linked page" do
        section_wiki = as(@user) { create(:wiki_page, title: "section_wiki", body: "[[Vocaloid#See also]]") }

        get wiki_pages_path, params: { search: { linked_to: "vocaloid" }}, as: :json
        assert_response :success
        assert_equal([section_wiki.id, @miku.id], response.parsed_body.pluck("id"))
      end

      should "search by embedded post ID or media asset ID without mixing them up" do
        asset_wiki = as(@user) { create(:wiki_page, title: "asset_wiki", body: "* !asset ##{@post.id}") }

        get wiki_pages_path, params: { search: { embedded_post_id: @post.id.to_s }}, as: :json
        assert_response :success
        assert_equal([@miku.id], response.parsed_body.pluck("id"))

        get wiki_pages_path, params: { search: { embedded_media_asset_id: @post.id.to_s }}, as: :json
        assert_response :success
        assert_equal([asset_wiki.id], response.parsed_body.pluck("id"))
      end
      should respond_to_search(not_linked_to: "vocaloid").with { [@picasso, @vocaloid, @deleted, @tagme] }

      should respond_to_search(other_names_match: "初音ミク").with { @miku }
      should respond_to_search(other_names_match: "初*").with { @miku }
      should respond_to_search(other_names_match: ["初*"]).with { @miku }
      should respond_to_search(other_names_match: ["初*", "foo"]).with { @miku }
      should respond_to_search(other_names_match: ["foo*", "初音ミク"]).with { @miku }
      should respond_to_search(other_names_match: ["foo*", "初*"]).with { @miku }
      should respond_to_search(other_names_match: ["foo*", "＊"]).with { [] }
      should respond_to_search(other_names_present: "true").with { @miku }
      should respond_to_search(other_names_present: "false").with { [@picasso, @vocaloid, @deleted, @tagme] }

      context "for a wiki with other names but no body" do
        setup do
          @no_body = as(@user) { create(:wiki_page, title: "no_body", other_names: ["空"], body: "") }
        end

        should respond_to_search(body_present: "false").with { @no_body }
        should respond_to_search(body_present: "true").with { [@picasso, @miku, @vocaloid, @deleted, @tagme] }
        should respond_to_search(body_present: "false", other_names_present: "true").with { @no_body }
      end

      should "render the body and other names search fields" do
        get wiki_pages_path
        assert_response :success
        assert_select "select[name='search[body_present]']"
        assert_select "select[name='search[other_names_present]']"
      end

      should respond_to_search(has_embedded_media: "true").with { [@miku] }
      should respond_to_search(has_embedded_media: "false").with { [@picasso, @vocaloid, @deleted, @tagme] }

      should respond_to_search(has_tag: "true").with { @miku }
      should respond_to_search(tag: { category: Tag.categories.character }).with { @miku }
      should respond_to_search(has_dtext_links: "true").with { @miku }
      should respond_to_search(has_artist: "true").with { @picasso }
      should respond_to_search(artist: { is_banned: "true" }).with { @picasso }

      should "return 422 for a tag param that's a string on the wiki pages listing" do
        get wiki_pages_path(search: { tag: "foo" })
        assert_response 422
      end

      should "redirect a quick search for a numeric title to the page with that title, not that ID" do
        as(create(:user)) { create(:wiki_page, title: "2000") }

        get wiki_pages_path(redirect: true, search: { title_normalize: "2000" })

        assert_redirected_to wiki_page_path("~2000")
      end
    end

    context "searching wiki pages" do
      should "combine the post_count order with every filter" do
        wiki_page = create(:wiki_page, title: "aaa", other_names: ["foo"])
        create(:tag, name: "aaa", post_count: 5)
        create(:wiki_page, title: "bbb", other_names: ["foo"], is_deleted: true)
        create(:wiki_page, title: "ccc", other_names: [])

        get wiki_pages_path(search: { order: "post_count", hide_deleted: "yes", other_names_present: "yes", created_at: ">2000-01-01", updated_at: ">2000-01-01", is_deleted: "false" }), as: :json
        assert_response :success
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))

        get wiki_pages_path(search: { order: "post_count", id: wiki_page.id, title: "aaa", other_names_match: "foo", title_or_body_matches: "aaa" }), as: :json
        assert_response :success
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))
      end

      should "combine the artist filter with the other names, deleted, and post_count order params" do
        create(:artist, name: "bkub")
        bkub = as(@user) { create(:wiki_page, title: "bkub") }
        as(@user) { create(:wiki_page, title: "touhou") }

        get wiki_pages_path(format: :json), params: { search: { artist: { name: "bkub" }, hide_deleted: "true", other_names_present: "false", order: "post_count" }}
        assert_response :success
        assert_equal([bkub.id], response.parsed_body.pluck("id"))

        get wiki_pages_path(format: :json), params: { search: { artist: { name: "bkub" }, hide_deleted: "true", other_names_present: "true", order: "post_count" }}
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "ignore case in accented letters in other_names_include_any_lower" do
        wiki_page = create(:wiki_page, other_names: ["É"])
        create(:wiki_page, other_names: ["e"])

        get wiki_pages_path(search: { other_names_include_any_lower: "é" }), as: :json
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))

        get wiki_pages_path(search: { other_names_include_any_lower: "É" }), as: :json
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))
      end

      should "find no wiki pages for other_names_match with only an underscore" do
        wiki = create(:wiki_page, title: "hatsune_miku", other_names: ["初音ミク"])
        create(:wiki_page, title: "no_other_names")

        get wiki_pages_path(search: { other_names_match: "初音ミク" }), as: :json
        assert_equal([wiki.id], response.parsed_body.pluck("id"))

        get wiki_pages_path(search: { other_names_match: "_" }), as: :json
        assert_response :success
        assert_equal([], response.parsed_body)
      end

      should "accept numbers and lists for other_names_match in JSON request bodies" do
        wiki_page = create(:wiki_page, other_names: ["5"])

        get wiki_pages_path, params: { search: { other_names_match: 5 }}, as: :json
        assert_response :success
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))

        get wiki_pages_path, params: { search: { other_names_match: ["5", "foo"] }}, as: :json
        assert_response :success
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))
      end

      should "find other names containing an apostrophe" do
        wiki_page = create(:wiki_page, other_names: ["a'b"])
        create(:wiki_page, other_names: ["ab"])

        get wiki_pages_path(search: { other_names_match: "a'b" }), as: :json
        assert_response :success
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))

        get wiki_pages_path(search: { other_names_match: "a'*" }), as: :json
        assert_response :success
        assert_equal([wiki_page.id], response.parsed_body.pluck("id"))
      end

      context "by title or body" do
        setup do
          @miku = as(@user) { create(:wiki_page, title: "hatsune_miku", body: "a singer") }
          as(@user) { create(:wiki_page, title: "kagamine_rin", body: "another singer") }
        end

        should "find a title typed with spaces" do
          get wiki_pages_path(format: :json), params: { search: { title_or_body_matches: "hatsune miku" }}

          assert_response :success
          assert_equal([@miku.id], response.parsed_body.pluck("id"))
        end

        should "find a title typed with a wildcard and underscores" do
          get wiki_pages_path(format: :json), params: { search: { title_or_body_matches: "*hatsune_mi*" }}

          assert_response :success
          assert_equal([@miku.id], response.parsed_body.pluck("id"))
        end
      end
    end

    context "show action" do
      setup do
        @wiki_page = as(@user) { create(:wiki_page) }
      end

      should "redirect to the title for an id" do
        get wiki_page_path(@wiki_page.id)
        assert_redirected_to wiki_page_path(@wiki_page.title)

        get wiki_page_path(@wiki_page.id), as: :json
        assert_response :success
      end

      should "redirect /wiki/show and /help to the wiki page" do
        as(@user) do
          create(:wiki_page, title: "foo_bar")
          create(:wiki_page, title: "help:api")
        end

        get "/wiki/show?title=foo%20bar"
        follow_redirect! while response.redirect?
        assert_response :success
        assert_equal("/wiki_pages/foo_bar", request.path)

        get "/help/api"
        follow_redirect! while response.redirect?
        assert_response :success
        assert_equal("/wiki_pages/help:api", request.path)
      end

      should "show a page with a title that ends in /edit" do
        as(@user) { create(:wiki_page, title: "a") }
        as(@user) { create(:wiki_page, title: "a/edit") }

        get wiki_page_path("a/edit")
        assert_response :success
        assert_select "#wiki-page-title", text: "a/edit"
      end

      should "show a page with a title that ends in a percent sign" do
        wiki_page = as(@user) { create(:wiki_page, title: "50%") }

        get wiki_page_path(wiki_page)
        assert_response :success
        assert_select "#wiki-page-title", text: "50%"
      end

      should "return a page with a slash or question mark in its title in the API" do
        as(@user) do
          create(:wiki_page, title: "a")
          create(:wiki_page, title: "a/edit")
          create(:wiki_page, title: "a/b")
          create(:wiki_page, title: "a?b")
        end

        get wiki_page_path("a/edit", format: :json)
        assert_response :success
        assert_equal("a/edit", response.parsed_body["title"])

        get wiki_page_path("a/b", format: :json)
        assert_response :success
        assert_equal("a/b", response.parsed_body["title"])

        get wiki_page_path("a?b", format: :json)
        assert_response :success
        assert_equal("a?b", response.parsed_body["title"])
      end

      should "show the other names of a tag" do
        as(@user) { @wiki_page.update!(other_names: ["初音ミク"]) }
        get wiki_page_path(@wiki_page.title)

        assert_response :success
        assert_select ".wiki-other-name", text: "初音ミク"
      end

      should "distinguish between an id and a title" do
        as(@user) { @wiki_page.update(title: "2019") }

        get wiki_page_path("~2019")
        assert_response :success

        get wiki_page_path(@wiki_page.id)
        assert_redirected_to wiki_page_path("~2019")

        get wiki_page_path("2019")
        assert_response 404
      end

      should "find a wiki page by title" do
        get wiki_page_path(@wiki_page.title)

        assert_response :success
        assert_select "h1", text: @wiki_page.pretty_title
      end

      should "show deleted posts in the post preview only if the user has deleted posts enabled" do
        post = create(:deleted_post, tag_string: @wiki_page.title)

        get_auth wiki_page_path(@wiki_page.title), create(:user, show_deleted_posts: true)
        assert_select ".recent-posts .post-preview[data-id='#{post.id}']"

        get_auth wiki_page_path(@wiki_page.title), @user
        assert_select ".recent-posts .post-preview[data-id='#{post.id}']", count: 0
      end

      should "render for a wiki without a tag" do
        @wiki_page = create(:wiki_page, title: "help:foo")
        get wiki_page_path(@wiki_page)

        assert(@wiki_page.tag.nil?)
        assert_response :success
      end

      should "show the 'does not exist' page for a nonexistent title" do
        get wiki_page_path("what")

        assert_response 404
        assert_select "#wiki-page-body", text: /This wiki page does not exist/
      end

      should "only show the 'create new wiki page' link to users who can create wiki pages" do
        get wiki_page_path("what")
        assert_select "#wiki-page-body a", text: "Create new wiki page", count: 0

        get_auth wiki_page_path("what"), @user
        assert_response 404
        assert_select "#wiki-page-body a[href=?]", new_wiki_page_path(wiki_page: { title: "what" }), text: "Create new wiki page"
      end

      should "link to the posts for a tag without a wiki page" do
        create(:tag, name: "what", post_count: 42)
        get wiki_page_path("what")

        assert_response 404
        assert_select "#subnav-menu a[href=?]", posts_path(tags: "what"), text: "Posts (42)"
      end

      should "return 404 for a title that's empty after it's normalized" do
        get wiki_page_path("_")
        assert_response 404

        get wiki_page_path("~")
        assert_response 404

        get wiki_page_path(" ")
        assert_response 404
      end

      should "return 404 to api requests for a nonexistent title" do
        get wiki_page_path("what"), as: :json
        assert_response 404
      end

      should "work for a title containing dots" do
        as(@user) { create(:wiki_page, title: "...") }

        get wiki_page_path("...")
        assert_response :success
        assert_equal("text/html", response.media_type)

        get wiki_page_path("....json")
        assert_response :success
        assert_equal("...", response.parsed_body["title"])

        get wiki_page_path("....xml")
        assert_response :success
        assert_equal("application/xml", response.media_type)
      end

      should "work for a title containing a file extension" do
        as(@user) { create(:wiki_page, title: "rnd.jpg") }
        as(@user) { create(:wiki_page, title: "touhou") }

        get wiki_page_path("rnd.jpg")
        assert_response :success
        assert_equal("text/html", response.media_type)

        get wiki_page_path("rnd.jpg.json")
        assert_response :success
        assert_equal("application/json", response.media_type)

        get wiki_page_path("rnd.jpg.xml")
        assert_response :success
        assert_equal("application/xml", response.media_type)

        get wiki_page_path("rnd.jpg.html")
        assert_response :success
        assert_equal("text/html", response.media_type)

        get wiki_page_path("rnd.jpg", format: "json")
        assert_response :success
        assert_equal("application/json", response.media_type)

        get wiki_page_path("touhou.json")
        assert_response :success
        assert_equal("application/json", response.media_type)
      end

      should "work for a title containing .json, .xml, or .html before the end" do
        as(@user) { create(:wiki_page, title: "foo.html5") }
        as(@user) { create(:wiki_page, title: "foo.xml_bar") }

        get wiki_page_path("foo.html5")
        assert_response :success
        assert_equal("text/html", response.media_type)

        get wiki_page_path("foo.html5.json")
        assert_response :success
        assert_equal("application/json", response.media_type)
        assert_equal("foo.html5", response.parsed_body["title"])

        get wiki_page_path("foo.xml_bar")
        assert_response :success
        assert_equal("text/html", response.media_type)
      end

      should "say when the wiki page is locked or deleted" do
        get wiki_page_path(@wiki_page.title)
        assert_select "#wiki-page-title", text: /\((locked|deleted)\)/, count: 0

        as(create(:builder_user)) { @wiki_page.update!(is_locked: true) }
        get wiki_page_path(@wiki_page.title)
        assert_response :success
        assert_select "#wiki-page-title", text: /\(locked\)/

        as(create(:builder_user)) { @wiki_page.update!(is_locked: false, is_deleted: true) }
        get wiki_page_path(@wiki_page.title)
        assert_response :success
        assert_select "#wiki-page-title", text: /\(deleted\)/
      end

      should "say when the tag is deprecated" do
        create(:tag, name: @wiki_page.title, is_deprecated: true)
        get wiki_page_path(@wiki_page.title)

        assert_response :success
        assert_select "#wiki-page-body .fineprint", text: /This tag is deprecated and can't be added to new posts/
      end

      should "link to the artist unless the artist is deleted" do
        artist = create(:artist, name: @wiki_page.title)
        get wiki_page_path(@wiki_page.title)
        assert_response :success
        assert_select "#wiki-page-body a[href=?]", artist_path(artist), text: "View artist"

        as(@user) { artist.update!(is_deleted: true) }
        get wiki_page_path(@wiki_page.title)
        assert_response :success
        assert_select "#wiki-page-body a", text: "View artist", count: 0
      end

      should "tell crawlers not to index a banned artist's page when shown to approvers" do
        create(:artist, name: @wiki_page.title, is_banned: true)
        get_auth wiki_page_path(@wiki_page.title), create(:approver)

        assert_response :success
        assert_select "meta[name=robots][content=noindex]"
      end

      should "mark banned artists as noindex" do
        @artist = create(:artist, name: @wiki_page.title, is_banned: true)
        get wiki_page_path(@wiki_page.title)

        assert_response 451
      end

      should "link to aliased artist tags" do
        create(:artist_tag, name: @wiki_page.title)
        create(:artist_tag, name: "new_name")
        as(@user) { create(:tag_alias, antecedent_name: @wiki_page.title, consequent_name: "new_name", status: "active") }

        get wiki_page_path(@wiki_page.title)

        assert_response :success
        assert_select ".fineprint", text: /This tag has been aliased to new_name/
        assert_select ".fineprint a.wiki-link[href=?]", show_or_new_artists_path(name: "new_name")
      end

      should "link to aliased wikis" do
        create(:general_tag, name: @wiki_page.title)
        create(:general_tag, name: "new_name")
        as(@user) { create(:tag_alias, antecedent_name: @wiki_page.title, consequent_name: "new_name", status: "active") }

        get wiki_page_path(@wiki_page.title)

        assert_response :success
        assert_select ".fineprint", text: /This tag has been aliased to new_name/
        assert_select ".fineprint a.wiki-link[href=?]", wiki_page_path("new_name")
      end

      should "show posts on wiki pages in safe mode when the newest posts are rated general" do
        wiki_page = create(:wiki_page, title: "bkub")
        post = create(:post, tag_string: "bkub", rating: "g")

        get wiki_page_path(wiki_page.title, safe_mode: true)
        assert_response :success
        assert_select ".recent-posts .post-preview[data-id='#{post.id}']", count: 1
      end

      should "show posts for a tag made of punctuation that ends in a parenthesis" do
        wiki_page = create(:wiki_page, title: ":)")
        post = create(:post, tag_string: ":)")
        create(:post, tag_string: "touhou")

        get wiki_page_path(wiki_page.title)
        assert_response :success
        assert_equal([post.id.to_s], css_select(".recent-posts .post-preview").pluck("data-id"))

        get css_select(".recent-posts-header a").first["href"]
        assert_response :success
        assert_equal([post.id.to_s], css_select(".post-preview").pluck("data-id"))
      end

      should "show posts for a tag that contains plus signs" do
        wiki_page = create(:wiki_page, title: "+_+")
        post = create(:post, tag_string: "+_+")
        create(:post, tag_string: "touhou")

        get wiki_page_path(wiki_page.title)
        assert_response :success
        assert_equal([post.id.to_s], css_select(".recent-posts .post-preview").pluck("data-id"))

        get css_select(".recent-posts-header a").first["href"]
        assert_response :success
        assert_equal([post.id.to_s], css_select(".post-preview").pluck("data-id"))
      end

      should "show posts for a tag that contains a colon" do
        wiki_page = create(:wiki_page, title: "a:b")
        post = create(:post, tag_string: "a:b")
        create(:post, tag_string: "touhou")

        get wiki_page_path(wiki_page.title)
        assert_response :success
        assert_equal([post.id.to_s], css_select(".recent-posts .post-preview").pluck("data-id"))

        get css_select(".recent-posts-header a").first["href"]
        assert_response :success
        assert_equal([post.id.to_s], css_select(".post-preview").pluck("data-id"))
      end

      should "say the search timed out when the search for the tag's posts times out" do
        create(:tag, name: "touhou", post_count: 1)
        wiki_page = create(:wiki_page, title: "touhou")
        PostQuery.any_instance.stubs(:paginated_posts).raises(ActiveRecord::QueryCanceled)
        get wiki_page_path(wiki_page.id)
        follow_redirect! if response.redirect?

        assert_response :success
        assert_select "#c-wiki-pages", text: /The search timed out/
      end

      should "use the first line of the wiki page as the page description" do
        wiki_page = create(:wiki_page, title: "hatsune_miku", body: "A virtual singer.\n\nSee also:")
        get wiki_page_path(wiki_page)

        assert_response :success
        assert_select "meta[name=description][content='A virtual singer.']", count: 1
      end

      context "for a user with safe mode enabled" do
        setup do
          @asset = create(:media_asset)
          @post = create(:post, rating: "e", md5: @asset.md5, media_asset: @asset)
          @image_url = @asset.variant(:"720x720").file_url
          @normal_user = create(:user)
          @safe_mode_user = create(:user, enable_safe_mode: true)
        end

        should "hide unsafe posts embedded in wiki pages" do
          wiki_page = as(@normal_user) { create(:wiki_page, body: "!post ##{@post.id}") }

          get_auth wiki_page_path(wiki_page), @normal_user
          assert_select ".dtext-media-embed a[href='#{post_path(@post)}'] img[src='#{@image_url}']", count: 1

          get_auth wiki_page_path(wiki_page), @safe_mode_user
          assert_select ".dtext-media-embed a.inactive-link[href='#{post_path(@post)}']", count: 1
          assert_not_includes(response.body, @asset.md5)
        end

        should "hide unsafe media assets embedded in wiki pages" do
          wiki_page = as(@normal_user) { create(:wiki_page, body: "!asset ##{@asset.id}") }

          get_auth wiki_page_path(wiki_page), @normal_user
          assert_select ".dtext-media-embed a[href='#{media_asset_path(@asset)}'] img[src='#{@image_url}']", count: 1

          get_auth wiki_page_path(wiki_page), @safe_mode_user
          assert_select ".dtext-media-embed a.inactive-link[href='#{media_asset_path(@asset)}']", count: 1
          assert_not_includes(response.body, @asset.md5)
        end
      end

      should "show a placeholder for embedded posts with restricted tags, even to Gold users" do
        stub_const(Post, :RESTRICTED_TAGS_REGEX, /(?:^| )restricted_tag(?:$| )/) do
          gold = create(:gold_user)
          restricted = create(:post, tag_string: "restricted_tag")
          visible = create(:post, tag_string: "touhou")
          wiki = as(create(:user)) { create(:wiki_page, body: "!post ##{restricted.id}\n\n!post ##{visible.id}") }

          get_auth post_path(restricted), gold
          assert_response :success
          assert_select "#image"

          get_auth wiki_page_path(wiki), gold
          assert_response :success
          assert_select ".dtext-media-embed[data-id='#{restricted.id}']", text: "This post is unavailable."
          assert_select ".dtext-media-embed[data-id='#{restricted.id}'] img", count: 0
          assert_select ".dtext-media-embed[data-id='#{visible.id}'] img", count: 1
          assert_no_match(/#{restricted.md5}/, response.body)
        end
      end
    end

    context "show_or_new action" do
      setup do
        @wiki_page = as(@user) { create(:wiki_page) }
      end

      should "redirect when given a title" do
        get show_or_new_wiki_pages_path, params: { title: @wiki_page.title }
        assert_redirected_to(@wiki_page)
      end

      should "redirect when given a nonexistent title" do
        get show_or_new_wiki_pages_path, params: { title: "what" }
        assert_redirected_to wiki_page_path("what")
      end

      should "redirect when given a blank title" do
        get show_or_new_wiki_pages_path
        assert_redirected_to new_wiki_page_path
      end

      should "return 400 for a title param that isn't a string" do
        get show_or_new_wiki_pages_path, params: { title: { x: "y" }}
        assert_response 400

        get show_or_new_wiki_pages_path, params: { title: ["y"] }
        assert_response 400
      end

      should "redirect to the page named true for a title param that's a boolean" do
        post show_or_new_wiki_pages_path, params: { title: true }, as: :json, headers: { "X-HTTP-Method-Override" => "GET" }
        assert_redirected_to wiki_page_path("true")
      end

      should "redirect to the page when the title has special characters" do
        as(create(:user)) { create(:wiki_page, title: "a/b?c#d&e%20f") }

        get show_or_new_wiki_pages_path(title: "a/b?c#d&e%20f")
        assert_response :redirect
        follow_redirect!

        assert_response :success
        assert_select "#wiki-page-title", text: "a/b?c#d&e%20f"
      end
    end

    context "for a nonexistent wiki page" do
      should "return 404" do
        get_auth edit_wiki_page_path("nonexistent"), @mod
        assert_response 404

        put_auth wiki_page_path("nonexistent"), @mod, params: { wiki_page: { body: "x" }}
        assert_response 404

        put_auth revert_wiki_page_path("nonexistent"), @mod, params: { version_id: 1 }
        assert_response 404

        delete_auth wiki_page_path("nonexistent"), create(:admin_user)
        assert_response 404
      end
    end

    context "new action" do
      should "render" do
        get_auth new_wiki_page_path, @mod, params: { wiki_page: { title: "test" }}
        assert_response :success
        assert_select "input.button-primary[type=submit][value=Create]"
      end

      should "say when the tag is deprecated" do
        create(:tag, name: "bad_tag", is_deprecated: true)
        create(:tag, name: "good_tag")

        get_auth new_wiki_page_path(wiki_page: { title: "bad_tag" }), @mod
        assert_response :success
        assert_select "p", text: /This tag is deprecated and can't be added to new posts/

        get_auth new_wiki_page_path(wiki_page: { title: "good_tag" }), @mod
        assert_response :success
        assert_select "p", text: /This tag is deprecated/, count: 0
      end

      should "render without a title" do
        get_auth new_wiki_page_path, @mod

        assert_response :success
        assert_select "form[action='#{wiki_pages_path}'] input[name='wiki_page[title]']"
      end

      should "say that the page doesn't exist when it doesn't" do
        get_auth new_wiki_page_path(wiki_page: { title: "touhou" }), @user

        assert_response :success
        assert_select "#new-wiki-page-notice", text: /does not yet exist/
      end

      should "have an other names field for tags that aren't artists" do
        create(:character_tag, name: "hatsune_miku")

        get_auth new_wiki_page_path(wiki_page: { title: "hatsune_miku" }), @user

        assert_response :success
        assert_select "input[name='wiki_page[other_names_string]']"
      end
    end

    context "edit action" do
      should "render" do
        @wiki_page = as(@user) { create(:wiki_page) }
        get_auth edit_wiki_page_path(@wiki_page), @user
        assert_response :success
        assert_select "input.button-primary[type=submit][value=Update]"
      end

      should "only let builders lock the page" do
        @wiki_page = as(@user) { create(:wiki_page) }
        get_auth edit_wiki_page_path(@wiki_page), @user
        assert_response :success
        assert_select "input[name='wiki_page[is_locked]']", count: 0

        get_auth edit_wiki_page_path(@wiki_page), create(:builder_user)
        assert_response :success
        assert_select "input[type=checkbox][name='wiki_page[is_locked]']"
      end

      should "show a Delete link for active pages and an Undelete link for deleted pages" do
        @wiki_page = as(@user) { create(:wiki_page) }
        get_auth edit_wiki_page_path(@wiki_page), @user
        assert_select "#subnav-menu a[data-params='wiki_page[is_deleted]=true']", text: "Delete"

        as(@user) { @wiki_page.update!(is_deleted: true) }
        get_auth edit_wiki_page_path(@wiki_page), @user
        assert_response :success
        assert_select "#subnav-menu a[data-params='wiki_page[is_deleted]=false']", text: "Undelete"
      end

      should "check the locked and deleted checkboxes for a locked and deleted page" do
        wiki_page = create(:wiki_page, title: "foo", is_locked: true, is_deleted: true)

        get_auth edit_wiki_page_path(wiki_page), create(:builder_user)

        assert_response :success
        assert_select "input[type=checkbox][name='wiki_page[is_locked]'][checked]"
        assert_select "input[type=checkbox][name='wiki_page[is_deleted]'][checked]"
      end
    end

    context "create action" do
      should "return an error for a missing title" do
        assert_no_difference("WikiPage.count") do
          post_auth wiki_pages_path, @user, params: { wiki_page: { body: "abc" }}, as: :json
        end

        assert_response 422
        assert_includes(response.parsed_body.dig("errors", "title"), "can't be blank")
      end

      should "create a wiki_page" do
        assert_difference("WikiPage.count", 1) do
          post_auth wiki_pages_path, @user, params: { wiki_page: { title: "abc", body: "abc" }}
          assert_redirected_to(wiki_page_path(WikiPage.last))
        end
      end

      should "not allow banned users to create wiki pages" do
        assert_no_difference("WikiPage.count") do
          post_auth wiki_pages_path, create(:banned_user), params: { wiki_page: { title: "abc", body: "abc" }}
          assert_response 403
        end
      end

      should "rate limit invalid wiki pages separately" do
        post_auth wiki_pages_path, @user, params: { wiki_page: { title: "", body: "abc" }}
        assert_rate_limit("wiki_pages:write:invalid", per_minute: 60, burst: 1)
      end

      should "not allow other names for an artist tag" do
        create(:artist_tag, name: "bkub")

        post_auth wiki_pages_path, @user, params: { wiki_page: { title: "bkub", body: "abc", other_names_string: "foo" }}, as: :json

        assert_response 422
        assert_equal(["An artist wiki can't have other names"], response.parsed_body.dig("errors", "base"))
      end
    end

    context "update action" do
      setup do
        as(@user) do
          @tag = create(:tag, name: "foo", post_count: 42)
          @wiki_page = create(:wiki_page, title: "foo")
          @builder = create(:builder_user)
        end
      end

      should "update a wiki_page" do
        put_auth wiki_page_path(@wiki_page), @user, params: { wiki_page: { body: "xyz" }}

        assert_redirected_to wiki_page_path(@wiki_page)
        assert_equal("xyz", @wiki_page.reload.body)
      end

      should "show an error when undeleting a wiki page with no body" do
        wiki_page = create(:wiki_page, body: "", is_deleted: true)
        put_auth wiki_page_path(wiki_page.id), @user, params: { wiki_page: { is_deleted: false }}, xhr: true

        assert_js_notice(:error, "Body can't be blank")
        assert_equal(true, wiki_page.reload.is_deleted?)
      end

      should "not allow members to edit locked wiki pages" do
        as(@user) { @wiki_page.update!(is_locked: true) }
        put_auth wiki_page_path(@wiki_page), @user, params: { wiki_page: { body: "xyz" }}

        assert_response 403
        assert_not_equal("xyz", @wiki_page.reload.body)
      end

      should "allow builders to edit locked wiki pages" do
        as(@builder) { @wiki_page.update!(is_locked: true) }
        put_auth wiki_page_path(@wiki_page), @builder, params: { wiki_page: { body: "xyz" }}

        assert_redirected_to wiki_page_path(@wiki_page)
        assert_equal("xyz", @wiki_page.reload.body)
      end

      should "not allow members to edit the is_locked flag" do
        put_auth wiki_page_path(@wiki_page), @user, params: { wiki_page: { is_locked: true }}

        assert_response 403
        assert_equal(false, @wiki_page.reload.is_locked)
      end

      should "allow builders to edit the is_locked flag" do
        put_auth wiki_page_path(@wiki_page), @builder, params: { wiki_page: { is_locked: true }}

        assert_redirected_to wiki_page_path(@wiki_page)
        assert_equal(true, @wiki_page.reload.is_locked)
      end

      should "warn about renaming a wiki page with a non-empty tag" do
        put_auth wiki_page_path(@wiki_page), @mod, params: { wiki_page: { title: "bar" }}
        assert_equal(1, flash[:notice].scan("still has 42 posts").size)
      end

      should "warn about other wiki pages that link to the old title" do
        wiki_page = as(@user) { create(:wiki_page, title: "old_title", body: "text") }
        as(@user) { create(:wiki_page, title: "other", body: "[[old_title]]") }

        put_auth wiki_page_path(wiki_page), @user, params: { wiki_page: { title: "bar" }}
        assert_match(/\[\[old_title\]\] is still linked from "1 other wiki page"/, flash[:notice])
      end

      should "rate limit edits by level and experience" do
        wiki_page = as(@mod) { create(:wiki_page) }
        member = create(:user)

        put_auth wiki_page_path(wiki_page), @builder, params: { wiki_page: { body: "aaa" }}
        assert_rate_limit("wiki_pages:write", per_minute: 8, burst: 120)

        put_auth wiki_page_path(wiki_page), member, params: { wiki_page: { body: "bbb" }}
        assert_rate_limit("wiki_pages:write", per_minute: 2.0 / 3, burst: 10)

        travel(25.hours)
        put_auth wiki_page_path(wiki_page), member, params: { wiki_page: { body: "ccc" }}
        assert_rate_limit("wiki_pages:write", per_minute: 2, burst: 30)
      end

      should "rate limit edits by new editors to the wikis of large tags separately" do
        put_auth wiki_page_path(@wiki_page), @builder, params: { wiki_page: { body: "abc" }}
        assert_rate_limit("wiki_pages:write", per_minute: 8, burst: 120)

        put_auth wiki_page_path(@wiki_page), create(:user), params: { wiki_page: { body: "xyz" }}
        assert_rate_limit("wiki_pages:write:large", per_minute: 2.0 / 3, burst: 1)
      end

      should "rate limit repeated edits to the same wiki page separately, even for builders" do
        2.times { |n| put_auth wiki_page_path(@wiki_page), @builder, params: { wiki_page: { body: "edit #{n}" }} }
        assert_rate_limit("wiki_pages:write:wiki-page-#{@wiki_page.id}", per_minute: 4, burst: 10)
      end

      should "be shown, edited, saved, and found by quick search when the title has a slash" do
        as(@user) { create(:wiki_page, title: "fate/stay_night") }

        get "/wiki_pages/fate%2Fstay_night"
        assert_response :success
        assert_select "#wiki-page-title", text: "fate/stay night"

        get_auth "/wiki_pages/fate%2Fstay_night/edit", @user
        assert_response :success
        assert_select "#subnav-menu a", text: "Delete"

        put_auth "/wiki_pages/fate%2Fstay_night", @user, params: { wiki_page: { body: "a visual novel" }}
        assert_redirected_to "/wiki_pages/fate%2Fstay_night"

        follow_redirect!
        assert_response :success
        assert_select "#wiki-page-body", text: /a visual novel/

        get wiki_pages_path(redirect: true, search: { title_normalize: "fate/stay_night" })
        assert_redirected_to "/wiki_pages/fate%2Fstay_night"
      end

      should "be shown, edited, saved, and found by quick search when the title has ?, #, and &" do
        as(@user) { create(:wiki_page, title: "a&b?c#d") }

        get "/wiki_pages/a&b%3Fc%23d"
        assert_response :success
        assert_select "#wiki-page-title", text: "a&b?c#d"

        get_auth "/wiki_pages/a&b%3Fc%23d/edit", @user
        assert_response :success
        assert_select "#subnav-menu a", text: "Delete"

        put_auth "/wiki_pages/a&b%3Fc%23d", @user, params: { wiki_page: { body: "a visual novel" }}
        assert_redirected_to "/wiki_pages/a&b%3Fc%23d"

        follow_redirect!
        assert_response :success
        assert_select "#wiki-page-body", text: /a visual novel/

        get wiki_pages_path(redirect: true, search: { title_normalize: "a&b?c#d" })
        assert_redirected_to "/wiki_pages/a&b%3Fc%23d"
      end

      should "still save to the same wiki page after a rename fails" do
        old_title = as(@user) { create(:wiki_page, title: "old_title") }
        as(@user) { create(:wiki_page, title: "bar") }

        put_auth wiki_page_path("old_title"), @user, params: { wiki_page: { title: "bar", body: "xyz" }}
        assert_response :success
        assert_match(/Title has already been taken/, response.body)
        assert_select "#form-content form[action='/wiki_pages/#{old_title.id}']"

        put_auth wiki_page_path("old_title"), @user, params: { wiki_page: { title: "", body: "xyz" }}
        assert_response :success
        assert_match(/Title can't be blank/, response.body)
        assert_select "#form-content form[action='/wiki_pages/#{old_title.id}']"
      end

      should "save a wiki page's other names as empty" do
        wiki_page = as(@user) { create(:wiki_page, title: "touhou", body: "bar", other_names: ["baz"]) }
        put_auth wiki_page_path(wiki_page, format: :json), @user, params: { wiki_page: { other_names: nil }}, as: :json

        assert_response :success
        assert_equal([], wiki_page.reload.other_names)
      end

      should "save a wiki page's body as empty and still show its pages" do
        wiki_page = as(@user) { create(:wiki_page, title: "touhou", body: "bar", other_names: ["baz"]) }
        put_auth wiki_page_path(wiki_page, format: :json), @user, params: { wiki_page: { body: nil }}, as: :json

        assert_response :success
        assert_equal("", wiki_page.reload.body)

        get wiki_page_path(wiki_page)
        assert_response :success

        get wiki_page_path(wiki_page, format: :json)
        assert_response :success

        get edit_wiki_page_path(wiki_page)
        assert_response :success

        get wiki_page_versions_path(search: { wiki_page_id: wiki_page.id })
        assert_response :success

        get wiki_page_version_path(wiki_page.versions.last)
        assert_response :success
      end

      should "allow a page with other names to be renamed to a general tag" do
        user = create(:user)
        create(:general_tag, name: "some_tag")
        wiki_page = as(user) { create(:wiki_page, title: "touhou", other_names: ["bar"]) }
        put_auth wiki_page_path(wiki_page.id, format: :json), user, params: { wiki_page: { title: "some_tag" }}, as: :json

        assert_response 204
        assert_equal("some_tag", wiki_page.reload.title)
        assert_equal(["bar"], wiki_page.other_names)
      end

      should "allow editing the body and removing the other names after the page is moved to an artist tag" do
        admin = create(:admin_user)
        create(:artist_tag, name: "bob_(artist)")
        wiki_page = as(admin) { create(:wiki_page, title: "bob", body: "old", other_names: ["bar"]) }
        create_bur!("alias bob -> bob_(artist)", admin)
        assert_equal("bob_(artist)", wiki_page.reload.title)

        put_auth wiki_page_path(wiki_page.id), admin, params: { wiki_page: { body: "new", other_names_string: "bar" }}
        assert_equal("new", wiki_page.reload.body)

        put_auth wiki_page_path(wiki_page.id), admin, params: { wiki_page: { other_names_string: "" }}
        assert_equal([], wiki_page.reload.other_names)
      end

      should "add to the last version when the same user edits the page again within an hour" do
        wiki_page = as(@user) { create(:wiki_page, title: "touhou", body: "first") }
        travel(30.minutes)
        put_auth wiki_page_path(wiki_page), @user, params: { wiki_page: { body: "second" }}

        assert_redirected_to wiki_page_path(wiki_page)
        assert_equal(["second"], wiki_page.versions.pluck(:body))
      end

      should "make a new version when the same user edits the page again after an hour" do
        wiki_page = as(@user) { create(:wiki_page, title: "touhou", body: "first") }
        travel(2.hours)
        put_auth wiki_page_path(wiki_page), @user, params: { wiki_page: { body: "second" }}

        assert_redirected_to wiki_page_path(wiki_page)
        assert_equal(["first", "second"], wiki_page.versions.pluck(:body))
      end

      should "make a new version when another user edits the page within an hour" do
        wiki_page = as(@user) { create(:wiki_page, title: "touhou", body: "first") }
        editor = create(:user)
        travel(30.minutes)
        put_auth wiki_page_path(wiki_page), editor, params: { wiki_page: { body: "second" }}

        assert_redirected_to wiki_page_path(wiki_page)
        assert_equal([[@user.id, "first"], [editor.id, "second"]], wiki_page.versions.pluck(:updater_id, :body))
      end

      should "redirect to the page by title after a page with a numeric title is created, updated, reverted, or deleted" do
        user = create(:builder_user)

        post_auth wiki_pages_path, user, params: { wiki_page: { title: "4321", body: "one" }}
        assert_redirected_to "/wiki_pages/~4321"
        wiki_page = WikiPage.find_by!(title: "4321")

        put_auth wiki_page_path(wiki_page), user, params: { wiki_page: { body: "two" }}
        assert_redirected_to "/wiki_pages/~4321"
        assert_equal("two", wiki_page.reload.body)

        put_auth revert_wiki_page_path(wiki_page), user, params: { version_id: wiki_page.versions.first.id }
        assert_redirected_to "/wiki_pages/~4321"

        delete_auth wiki_page_path(wiki_page), user
        assert_redirected_to "/wiki_pages/~4321"
        assert_equal(true, wiki_page.reload.is_deleted?)
      end
    end

    context "destroy action" do
      setup do
        @wiki_page = as(@user) { create(:wiki_page) }
        @mod = create(:mod_user)
      end

      should "destroy a wiki_page" do
        delete_auth wiki_page_path(@wiki_page), @mod
        @wiki_page.reload
        assert_equal(true, @wiki_page.is_deleted?)
      end

      should "not allow members to delete locked wiki pages" do
        as(@mod) { @wiki_page.update!(is_locked: true) }
        delete_auth wiki_page_path(@wiki_page), @user

        assert_response 403
        assert_equal(false, @wiki_page.reload.is_deleted?)
      end

      should "not allow banned users to delete wiki pages" do
        delete_auth wiki_page_path(@wiki_page), create(:banned_user)

        assert_response 403
        assert_equal(false, @wiki_page.reload.is_deleted?)
      end
    end

    context "revert action" do
      setup do
        as(@user) do
          @wiki_page = create(:wiki_page, body: "1")
          travel(1.day)
          @wiki_page.update(body: "1 2")
          travel(2.days)
          @wiki_page.update(body: "1 2 3")
        end
      end

      should "revert to a previous version" do
        version = @wiki_page.versions.first
        assert_equal("1", version.body)
        put_auth revert_wiki_page_path(@wiki_page), @user, params: { version_id: version.id }
        @wiki_page.reload
        assert_equal("1", @wiki_page.body)
      end

      should "allow reverting to a version that has too many links" do
        body = (0..WikiPage::MAX_LINKS).map { |i| "[[tag_#{i}]]" }.join(" ")
        wiki_page = build(:wiki_page, body: body)
        as(@user) { wiki_page.save!(validate: false) }
        travel(1.day)
        as(@user) { wiki_page.update!(body: "vandalized") }

        put_auth revert_wiki_page_path(wiki_page), @user, params: { version_id: wiki_page.versions.first.id }

        assert_redirected_to wiki_page
        assert_equal(body, wiki_page.reload.body)
      end

      should "show an error if the old title is taken" do
        version = @wiki_page.versions.first
        as(@user) { @wiki_page.update!(title: "new_title") }
        as(@user) { create(:wiki_page, title: version.title) }

        put_auth revert_wiki_page_path(@wiki_page), @user, params: { version_id: version.id }
        assert_response :success
        assert_match(/Title has already been taken/, response.body)
        assert_equal("new_title", @wiki_page.reload.title)
      end

      should "not allow reverting to a previous version of another wiki page" do
        @wiki_page2 = as(@user) { create(:wiki_page) }

        put_auth revert_wiki_page_path(@wiki_page), @user, params: { version_id: @wiki_page2.versions.first.id }
        @wiki_page.reload

        assert_not_equal(@wiki_page.body, @wiki_page2.body)
        assert_response :missing
      end

      should "not lock the page when reverting to a locked version" do
        @builder = create(:builder_user)
        as(@builder) { @wiki_page.update!(is_locked: true) }
        locked_version = @wiki_page.versions.last
        travel(2.hours)
        as(@builder) { @wiki_page.update!(is_locked: false, body: "unlocked") }

        put_auth revert_wiki_page_path(@wiki_page), @user, params: { version_id: locked_version.id }

        assert_redirected_to @wiki_page
        assert_equal(true, locked_version.reload.is_locked)
        assert_equal("1 2 3", @wiki_page.reload.body)
        assert_equal(false, @wiki_page.is_locked?)
      end

      should "unlock the page when a builder reverts to an unlocked version" do
        @builder = create(:builder_user)
        version = @wiki_page.versions.first
        as(@builder) { @wiki_page.update!(is_locked: true) }

        put_auth revert_wiki_page_path(@wiki_page), @builder, params: { version_id: version.id }

        assert_redirected_to @wiki_page
        assert_equal("1", @wiki_page.reload.body)
        assert_equal(false, @wiki_page.is_locked?)
      end

      should "lock the page when a builder reverts to a locked version" do
        @builder = create(:builder_user)
        as(@builder) { @wiki_page.update!(is_locked: true) }
        locked_version = @wiki_page.versions.last
        travel(2.hours)
        as(@builder) { @wiki_page.update!(is_locked: false, body: "unlocked") }

        put_auth revert_wiki_page_path(@wiki_page), @builder, params: { version_id: locked_version.id }

        assert_redirected_to @wiki_page
        assert_equal("1 2 3", @wiki_page.reload.body)
        assert_equal(true, @wiki_page.is_locked?)
      end

      should "return 400 for a version_id param that is an array or hash" do
        put_auth revert_wiki_page_path(@wiki_page), @user, params: { version_id: [@wiki_page.versions.first.id] }
        assert_response 400

        put_auth revert_wiki_page_path(@wiki_page), @user, params: { version_id: { a: @wiki_page.versions.first.id }}
        assert_response 400
      end

      should "update the wiki links when a page is edited and reverted" do
        other_user = create(:user)
        wiki_page = as(@user) { create(:wiki_page, title: "page", body: "[[foo]]") }
        put_auth wiki_page_path(wiki_page), other_user, params: { wiki_page: { body: "[[baz]]" }}
        assert_equal(2, wiki_page.versions.count)

        get wiki_pages_path(search: { linked_to: "foo" }, format: :json)
        assert_equal([], response.parsed_body.pluck("title"))
        get wiki_pages_path(search: { linked_to: "baz" }, format: :json)
        assert_equal(["page"], response.parsed_body.pluck("title"))

        put_auth revert_wiki_page_path(wiki_page), @user, params: { version_id: wiki_page.versions.first.id }
        assert_equal("[[foo]]", wiki_page.reload.body)

        get wiki_pages_path(search: { linked_to: "foo" }, format: :json)
        assert_equal(["page"], response.parsed_body.pluck("title"))
        get wiki_pages_path(search: { linked_to: "baz" }, format: :json)
        assert_equal([], response.parsed_body.pluck("title"))
      end
    end
  end
end
