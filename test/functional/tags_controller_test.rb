require "test_helper"

class TagsControllerTest < ActionDispatch::IntegrationTest
  context "The tags controller" do
    setup do
      @user = create(:builder_user)
      @tag = create(:tag, name: "touhou", category: Tag.categories.copyright, post_count: 1)
    end

    should "return 404 for actions that don't exist" do
      @admin = create(:admin_user)

      post_auth "/tags", @admin, params: { tag: { name: "foo" }}
      assert_response 404

      get_auth "/tags/new", @admin
      assert_response 404

      delete_auth "/tags/#{@tag.id}", @admin
      assert_response 404
    end

    context "index action" do
      should "return 422 for true/false params that aren't true or false" do
        get tags_path, params: { search: { is_empty: "abc" }}, as: :json
        assert_response 422
        assert_equal("is_empty must be true or false", response.parsed_body["message"])

        get tags_path, params: { search: { hide_empty: "abc" }}, as: :json
        assert_response 422
      end

      should "list the tags" do
        get tags_path

        assert_response :success
        assert_select "td", text: /touhou/
      end

      should "redirect /tag to the same search" do
        tag = create(:tag, name: "aaa", category: Tag.categories.artist, post_count: 1)
        create(:tag, name: "aab", category: Tag.categories.general, post_count: 1)
        create(:tag, name: "bbb", category: Tag.categories.artist, post_count: 1)

        get "/tag?name=a*&order=date&type=1"
        follow_redirect! while response.redirect?

        assert_response :success
        assert_select "#tags-table tbody tr", count: 1
        assert_select "#tag-#{tag.id}"
      end

      should "include empty tags in the API, but not in HTML" do
        tag = create(:tag, post_count: 0)

        get tags_path
        assert_response :success
        assert_select "#tag-#{tag.id}", count: 0

        get tags_path(format: :json)
        assert_response :success
        assert_equal([tag.id, @tag.id], response.parsed_body.pluck("id"))
      end

      should "show which alias matched the search" do
        tag_alias = create(:tag_alias, antecedent_name: "toho", consequent_name: @tag.name)

        get tags_path(search: { name_or_alias_matches: "toho" })
        assert_response :success
        assert_select "#tag-#{@tag.id} a[href='#{tag_alias_path(tag_alias)}']", text: "toho"
      end

      should "link to untagged and mistagged posts in the menu for general tags, but not for meta tags" do
        create(:tag, name: "solo")
        create(:meta_tag, name: "highres")

        get tags_path(search: { name: "solo" })
        assert_response :success
        assert_select "a", text: "Untagged posts"
        assert_select "a", text: "Mistagged posts"

        get tags_path(search: { name: "highres" })
        assert_response :success
        assert_select "a", text: "Related tags"
        assert_select "a", text: "Untagged posts", count: 0
        assert_select "a", text: "Mistagged posts", count: 0
      end

      should "show the matching alias for a wildcard search with a space" do
        create(:tag, name: "black_hair", post_count: 10)
        create(:tag_alias, antecedent_name: "dark_hair", consequent_name: "black_hair")

        get tags_path(search: { name_or_alias_matches: "dark_h*" })
        assert_select "a.fineprint", text: "dark_hair"

        get tags_path(search: { name_or_alias_matches: "dark h*" })
        assert_select "a.fineprint", text: "dark_hair"
      end

      should "render for a sitemap" do
        get tags_path(format: :sitemap)
        assert_response :success
        assert_equal(Tag.count, response.parsed_body.css("urlset url loc").size)
      end

      should "link back to the first and last pages on a page past the last one" do
        create(:tag, name: "bow_red")
        create(:tag, name: "bow_blue")
        create(:tag, name: "bow_green")

        get tags_path(limit: 1, page: 50, search: { name_matches: "bow_*" })
        assert_response :success
        assert_select ".paginator a[href*='page=1&']", text: "1", count: 1
        assert_select ".paginator a[href*='page=3&']", text: "3", count: 1
        assert_select ".paginator a.paginator-next", count: 0
      end

      should "lead back to the newest page through Previous on a sequential page" do
        tags = create_list(:tag, 2, post_count: 1)

        get tags_path(page: "b#{tags.first.id}", limit: 2)
        assert_response :success
        assert_select "#c-tags tbody tr", count: 1
        assert_select "a.paginator-next", count: 0

        get css_select("a.paginator-prev").first["href"]
        assert_response :success
        assert_select "#c-tags tbody tr", count: 2
        assert_select "a.paginator-prev", count: 0
        assert_select "a.paginator-next", count: 1
      end

      should "escape tags with special characters in the sitemap" do
        create(:tag, name: "a&b'<c>")

        get tags_path(format: :sitemap)

        assert_response :success
        xml = Nokogiri::XML(response.body, &:strict)
        assert_includes(xml.remove_namespaces!.xpath("//loc").map(&:text), "http://www.example.com/posts?tags=a%26b%27%3Cc%3E")
      end

      should "order tags with the same post count by id" do
        tags = create_list(:tag, 3, category: Tag.categories.meta, post_count: 5)

        get tags_path(search: { id: tags.map(&:id).join(","), category: Tag.categories.meta, order: "count" }, format: :json)
        assert_response :success
        assert_equal(tags.map(&:id).sort.reverse, response.parsed_body.pluck("id"))
      end

      should "use the default order when the order is an array or hash" do
        tag1 = create(:tag, name: "aaa")
        tag2 = create(:tag, name: "bbb")

        get tags_path(format: :json, search: { order: "name" })
        assert_equal([tag1.id, tag2.id, @tag.id], response.parsed_body.pluck("id"))

        get tags_path(format: :json, search: { order: ["name"] })
        assert_response :success
        assert_equal([tag2.id, tag1.id, @tag.id], response.parsed_body.pluck("id"))

        get tags_path(format: :json, search: { order: { x: "name" }})
        assert_response :success
        assert_equal([tag2.id, tag1.id, @tag.id], response.parsed_body.pluck("id"))
      end

      context "with blank search parameters" do
        should "strip the blank parameters with a redirect" do
          get tags_path, params: { search: { name: "touhou", category: "" }}
          assert_redirected_to tags_path(search: { name: "touhou" })
        end
      end

      context "searching" do
        setup do
          as(@user) do
            @miku = create(:character_tag, name: "miku")
            @hatsune_miku = create(:character_tag, name: "hatsune_miku")
            @wokada = create(:artist_tag, name: "wokada")
            @vocaloid = create(:copyright_tag, name: "vocaloid")
            @weapon = create(:tag, name: "weapon")
            @axe = create(:tag, name: "axe")
            @empty = create(:tag, name: "empty", post_count: 0)

            create(:tag_alias, antecedent_name: "miku", consequent_name: "hatsune_miku")
            create(:tag_implication, antecedent_name: "axe", consequent_name: "weapon")
            create(:wiki_page, title: "hatsune_miku", body: "[[vocaloid]]")
            create(:artist, name: "wokada")
          end
        end

        should respond_to_search.with { [@empty, @axe, @weapon, @vocaloid, @wokada, @hatsune_miku, @miku, @tag] }
        should respond_to_search(name_matches: "hatsune_miku").with { @hatsune_miku }
        should respond_to_search(name_matches: "*miku", order: "name").with { [@hatsune_miku, @miku] }
        should respond_to_search(name_matches: "w*", order: "date").with { [@weapon, @wokada] }
        should respond_to_search(name_normalize: "HATSUNE_MIKU  ").with { @hatsune_miku }
        should respond_to_search(name_normalize: "HATSUNE MIKU, Axe").with { [@axe, @hatsune_miku] }
        should respond_to_search(name_normalize: ["HATSUNE MIKU", "Axe"]).with { [@axe, @hatsune_miku] }
        should respond_to_search(name_or_alias_matches: "miku").with { [@hatsune_miku, @miku] }
        should respond_to_search(name_or_alias_matches: "*miku").with { [@hatsune_miku, @miku] }
        should respond_to_search(name_or_alias_matches: "miku", category: Tag.categories.character).with { [@hatsune_miku, @miku] }
        should respond_to_search(name_or_alias_matches: "miku", name: "miku").with { @miku }
        should respond_to_search(fuzzy_name_matches: "hatsune_mika", order: "similarity").with { @hatsune_miku }
        should respond_to_search(name: "empty", hide_empty: "true").with { [] }
        should respond_to_search(name: "empty", hide_empty: "false").with { [@empty] }
        should respond_to_search(name: "empty", is_empty: "true").with { [@empty] }
        should respond_to_search(name: "empty", is_empty: "false").with { [] }

        should "show the matching alias when the alias is searched with a space" do
          create(:tag_alias, antecedent_name: "diva_miku", consequent_name: "hatsune_miku")
          get tags_path(search: { name_or_alias_matches: "diva miku" })

          assert_response :success
          assert_select "a.fineprint", text: "diva_miku"
        end

        context "using includes" do
          should respond_to_search(name: "wokada", has_artist: "true").with { @wokada }
          should respond_to_search(name: "hatsune_miku", has_artist: "false").with { @hatsune_miku }
          should respond_to_search(name: "hatsune_miku", has_wiki_page: "true").with { @hatsune_miku }
          should respond_to_search(name: "vocaloid", has_wiki_page: "false").with { @vocaloid }
          should respond_to_search(consequent_aliases: { antecedent_name: "miku" }).with { @hatsune_miku }
          should respond_to_search(consequent_implications: { antecedent_name: "axe" }).with { @weapon }
          should respond_to_search(wiki_page: { body_matches: "*vocaloid*" }).with { @hatsune_miku }
          should respond_to_search(artist: { is_banned: "false" }).with { @wokada }
          should respond_to_search(has_dtext_links: "true").with { @vocaloid }

          should "include the aliased tag with only=aliased_tag" do
            get tags_path(format: :json), params: { search: { name_space: "miku vocaloid" }, only: "name,aliased_tag[name,category,is_deprecated]" }
            tags = response.parsed_body.index_by { it["name"] }

            assert_response :success
            assert_equal({ "name" => "hatsune_miku", "category" => Tag.categories.character, "is_deprecated" => false }, tags["miku"]["aliased_tag"])
            assert_nil(tags["vocaloid"]["aliased_tag"])
          end
        end
      end

      should "return 422 for a fuzzy search that isn't a string" do
        get tags_path, params: { search: { fuzzy_name_matches: ["touhou", "miku"], order: "similarity" }}, as: :json
        assert_response 422
        assert_equal("fuzzy_name_matches must be a string", response.parsed_body["message"])

        get tags_path, params: { search: { fuzzy_name_matches: { a: "touhou" }}}, as: :json
        assert_response 422
      end

      should "filter by true in the JSON body of a POST request sent as a GET" do
        deprecated = create(:tag, is_deprecated: true)
        create(:tag, is_deprecated: false)

        post tags_path, params: { search: { is_deprecated: true }}, headers: { "X-Http-Method-Override": "GET" }, as: :json
        assert_response :success
        assert_equal([deprecated.id], response.parsed_body.pluck("id"))
      end

      context "searching by name" do
        subject { Tag }

        should "treat backslashes literally when the search doesn't contain a '*' wildcard" do
          t1 = create(:tag, name: ":\\")    # the literal tag :\
          t2 = create(:tag, name: "\\\\//") # the literal tag \\//

          assert_search_equals([t1], name_or_alias_matches: ":\\")    # the literal tag :\
          assert_search_equals([t2], name_or_alias_matches: "\\\\//") # the literal tag \\//
          assert_search_equals([], name_or_alias_matches: ":\\\\")    # the literal tag :\\
        end

        should "find a tag with a backslash in its name by wildcard" do
          tag = create(:tag, name: "\\o/")
          create(:tag, name: "o/")

          assert_search_equals([tag], name_matches: "\\o*")
          assert_search_equals([tag], name_like: "\\o*")
        end
      end

      should "include the ID of each type of linked record with only=dtext_links[model[id]]" do
        wiki_page = create(:wiki_page, title: "about_touhou", body: "[[touhou]]")
        forum_post = create(:forum_post, body: "[[touhou]]")

        get tags_path(search: { name: "touhou" }, only: "dtext_links[model[id]]"), as: :json

        assert_response :success
        assert_equal([wiki_page.id, forum_post.id].sort, response.parsed_body.sole["dtext_links"].map { it.dig("model", "id") }.sort)
      end

      should "find a tag by name with the quick search box" do
        create(:tag, name: "bkub", post_count: 1)

        get tags_path
        param = css_select(".quick-search-form input[data-shortcut=q]").first["name"]
        get tags_path, params: { param => "touhou" }

        assert_response :success
        assert_select "#tags-table tbody tr", count: 1
        assert_select "#tag-#{@tag.id}"
      end

      should "link to a tag's forum discussions" do
        get tags_path

        assert_response :success
        assert_select "a[href=?]", forum_posts_path(search: { linked_to: "touhou" }), text: "Discussions"
      end
    end

    context "show action" do
      should "show the tag" do
        get tag_path(@tag)

        assert_response :success
        assert_select "h1", text: /touhou/
      end

      should "find the tag by name" do
        tag = create(:tag, name: "fate/stay_night")
        get tag_path("fate/stay_night")

        assert_response :success
        assert_select "h1", text: "Tag: #{tag.name}"
      end

      should "find a tag by name when the name ends in /edit or contains a question mark" do
        create(:tag, name: "a")
        create(:tag, name: "a/edit")
        create(:tag, name: "a?b")

        get tag_path("a/edit")
        assert_response :success
        assert_select "h1", text: "Tag: a/edit"

        get tag_path("a?b")
        assert_response :success
        assert_select "h1", text: "Tag: a?b"
      end

      should "return JSON for a name ending in .js when .json is added" do
        create(:tag, name: "p5.js")

        get "/tags/p5.js.json"
        assert_response :success
        assert_equal("p5.js", response.parsed_body["name"])
      end

      should "return JSON for a name that ends in /edit or contains a question mark" do
        create(:tag, name: "a")
        create(:tag, name: "a/edit")
        create(:tag, name: "a?b")

        get tag_path("a/edit", format: :json)
        assert_response :success
        assert_equal("a/edit", response.parsed_body["name"])

        get tag_path("a?b", format: :json)
        assert_response :success
        assert_equal("a?b", response.parsed_body["name"])
      end

      should "find the tag by a name with capital letters and spaces" do
        tag = create(:tag, name: "fate/stay_night")

        get tag_path("Fate/Stay Night", format: :json)
        assert_response :success
        assert_equal(tag.id, response.parsed_body["id"])
      end

      should "say when the tag is deprecated" do
        get tag_path(@tag)
        assert_select "li", text: /This tag is deprecated/, count: 0

        @tag.update!(is_deprecated: true, updater: @user)
        get tag_path(@tag)
        assert_response :success
        assert_select "li", text: /This tag is deprecated/
      end

      should "find the tag by name with a format" do
        tag = create(:tag, name: "k.k.")
        get tag_path("k.k.", format: :json)

        assert_response :success
        assert_equal(tag.id, response.parsed_body["id"])
      end

      should "find a tag with a name containing .json, .xml, or .html before the end" do
        tag = create(:tag, name: "foo.html5")
        create(:tag, name: "foo.xml_bar")

        get tag_path("foo.html5")
        assert_response :success
        assert_equal("text/html", response.media_type)

        get tag_path("foo.html5.json")
        assert_response :success
        assert_equal("application/json", response.media_type)
        assert_equal(tag.id, response.parsed_body["id"])

        get tag_path("foo.xml_bar")
        assert_response :success
        assert_equal("text/html", response.media_type)
      end

      should "find a tag with a numeric name by name when prefixed with ~" do
        tag = create(:tag, name: "2000")
        get tag_path("~2000", format: :json)

        assert_response :success
        assert_equal(tag.id, response.parsed_body["id"])
      end

      should "find the tag by ID before name when another tag's name is the same number" do
        numeric_tag = create(:tag, name: @tag.id.to_s)

        get tag_path(@tag.id.to_s, format: :json)
        assert_response :success
        assert_equal(@tag.id, response.parsed_body["id"])

        get tag_path("~#{@tag.id}", format: :json)
        assert_response :success
        assert_equal(numeric_tag.id, response.parsed_body["id"])
      end

      should "return 404 for a tag name that doesn't exist" do
        get tag_path("does_not_exist")
        assert_response 404
      end

      should "return 404 for a tag ID that's too large for the database" do
        get tag_path("99999999999999999999", format: :json)
        assert_response 404
      end
    end

    context "edit action" do
      should "render" do
        get_auth edit_tag_path(@tag), @user
        assert_response :success
        assert_select("#tag_category")
      end

      should "find the tag by name" do
        create(:tag, name: "fate/stay_night")
        get_auth edit_tag_path("fate/stay_night"), @user

        assert_response :success
        assert_select("#tag_category")
      end

      should "explain how to deprecate a tag to users who can't do it themselves" do
        tag = create(:tag, name: "log")
        get_auth edit_tag_path(tag), @user
        assert_response :success
        assert_select "#tag_is_deprecated", count: 0
        assert_select "a[href='#{new_wiki_page_path(wiki_page: { title: "log" })}']"

        as(@user) { create(:wiki_page, title: "log") }
        get_auth edit_tag_path(tag), @user
        assert_response :success
        assert_select "#tag_is_deprecated", count: 0
        assert_select "a[href='#{new_bulk_update_request_path(bulk_update_request: { script: "deprecate log" })}']"

        tag.update!(is_deprecated: true, updater: @user)
        get_auth edit_tag_path(tag), @user
        assert_response :success
        assert_select "#tag_is_deprecated", count: 0
        assert_select "a[href='#{new_bulk_update_request_path(bulk_update_request: { script: "undeprecate log" })}']"
      end

      should "let admins change whether a tag is deprecated" do
        tag = create(:tag, name: "log", is_deprecated: true)
        get_auth edit_tag_path(tag), create(:admin_user)

        assert_response :success
        assert_select "#tag_is_deprecated option[selected][value=true]", text: "Yes"
      end

      should "not give the option to change the category for a large tag" do
        @tag.update!(post_count: 201)
        get_auth edit_tag_path(@tag), @user
        assert_response :success
        assert_not_select("#tag_category")
      end

      should "not give the option to change the category for artist tags" do
        @tag = create(:tag, category: Tag.categories.artist)
        @artist = create(:artist, name: @tag.name)
        get_auth edit_tag_path(@tag), @user
        assert_response :success
        assert_not_select("#tag_category")
      end
    end

    context "update action" do
      setup do
        @mod = create(:moderator_user)
      end

      should "find the tag by name" do
        @tag = create(:tag, name: "fate/stay_night", category: Tag.categories.copyright, post_count: 0)
        put_auth tag_path("fate/stay_night"), @user, params: { tag: { category: Tag.categories.general }}

        assert_redirected_to tag_path(@tag)
        assert_equal(Tag.categories.general, @tag.reload.category)
      end

      should "not change the category to a malformed value" do
        @tag = create(:tag, category: Tag.categories.copyright, post_count: 0)

        put_auth tag_path(@tag), @user, params: { tag: { category: "abc" }, format: :json }
        assert_response 422
        assert_equal(Tag.categories.copyright, @tag.reload.category)

        put_auth tag_path(@tag), @user, params: { tag: { category: "1abc" }, format: :json }
        assert_response 422
        assert_equal(Tag.categories.copyright, @tag.reload.category)
      end

      should "show the edit form with an error for an unknown category" do
        put_auth tag_path(@tag), @user, params: { tag: { category: "99" }}
        assert_response :success
        assert_select "select[name='tag[category]']"
        assert_select "#a-edit", text: /Category is not included in the list/

        put_auth tag_path(@tag), @user, params: { tag: { category: "" }}
        assert_response :success
        assert_select "select[name='tag[category]']"
        assert_select "#a-edit", text: /Category is not included in the list/

        assert_equal(Tag.categories.copyright, @tag.reload.category)
      end

      should "update the category for an empty tag" do
        @tag = create(:tag, category: Tag.categories.copyright, post_count: 0)
        put_auth tag_path(@tag), @user, params: { tag: { category: Tag.categories.general }}

        assert_redirected_to tag_path(@tag)
        assert_equal(Tag.categories.general, @tag.reload.category)

        assert_equal(2, @tag.versions.count)

        assert_equal(1, @tag.first_version.version)
        assert_equal(@tag.created_at, @tag.first_version.created_at)
        assert_equal(@tag.created_at, @tag.first_version.updated_at)
        assert_nil(@tag.first_version.updater)
        assert_equal(Tag.categories.copyright, @tag.first_version.category)

        assert_equal(2, @tag.last_version.version)
        assert_equal(@user, @tag.last_version.updater)
        assert_equal(Tag.categories.general, @tag.last_version.category)
      end

      should "update the tag counts of posts when a tag's category is changed" do
        post = create(:post, tag_string: "bkub")
        put_auth tag_path(Tag.find_by_name("bkub")), @user, params: { tag: { category: Tag.categories.artist }}
        perform_enqueued_jobs(only: UpdateTagCategoryPostCountsJob)

        assert_equal(1, post.reload.tag_count_artist)
      end

      context "for a tag with >50 posts" do
        setup do
          @tag.update(post_count: 100)
        end

        should "not update the category for a member" do
          @member = create(:member_user)
          put_auth tag_path(@tag), @member, params: { tag: { category: Tag.categories.general }}

          assert_response 403
          assert_not_equal(Tag.categories.general, @tag.reload.category)
          assert_equal(0, @tag.versions.count)
        end

        should "update the category for a builder" do
          put_auth tag_path(@tag), @user, params: { tag: { category: Tag.categories.general }}

          assert_redirected_to @tag
          assert_equal(Tag.categories.general, @tag.reload.category)

          assert_equal(2, @tag.versions.count)
          assert_nil(@tag.first_version.updater)
          assert_equal(@user, @tag.last_version.updater)
          assert_equal(Tag.categories.copyright, @tag.first_version.category)
          assert_equal(Tag.categories.general, @tag.last_version.category)
        end
      end

      should "not change category when the tag is too large to be changed by a builder" do
        @tag = create(:tag, category: Tag.categories.general, post_count: 201)
        put_auth tag_path(@tag), @user, params: { tag: { category: Tag.categories.artist }}

        assert_response 403
        assert_equal(Tag.categories.general, @tag.reload.category)
        assert_equal(0, @tag.versions.count)
      end

      should "not change the category of an artist tag" do
        @tag = create(:tag, category: Tag.categories.artist)
        @artist = create(:artist, name: @tag.name)

        put_auth tag_path(@tag), @user, params: { tag: { category: Tag.categories.character }}
        assert_response 403
        assert(@tag.reload.artist?)
        assert_equal(0, @tag.versions.count)
      end

      should "not allow banned users to change the category" do
        put_auth tag_path(@tag), create(:banned_user), params: { tag: { category: Tag.categories.general }}

        assert_response 403
        assert_equal(Tag.categories.copyright, @tag.reload.category)
        assert_equal(0, @tag.versions.count)
      end

      context "for deprecation" do
        setup do
          @deprecated_tag = create(:tag, name: "bad_tag", category: Tag.categories.general, post_count: 0, is_deprecated: true)
          @nondeprecated_tag = create(:tag, name: "log", category: Tag.categories.general, post_count: 0)
          @normal_tag = create(:tag, name: "random", category: Tag.categories.general, post_count: 1000)
          create(:wiki_page, title: "bad_tag", body: "[[bad_tag]]")
          create(:wiki_page, title: "log", body: "[[log]]")
          create(:wiki_page, title: "random", body: "[[random]]")

          @normal_user = create(:member_user)
          @admin = create(:admin_user)
        end

        should "allow admins to deprecate a tag" do
          put_auth tag_path(@normal_tag), @admin, params: { tag: { is_deprecated: true }}

          assert_redirected_to @normal_tag
          assert_equal(true, @normal_tag.reload.is_deprecated?)

          assert_equal(2, @normal_tag.versions.count)
          assert_nil(@normal_tag.first_version.updater)
          assert_equal(@admin, @normal_tag.last_version.updater)
          assert_equal(false, @normal_tag.first_version.is_deprecated)
          assert_equal(true, @normal_tag.last_version.is_deprecated)
        end

        should "allow admins to undeprecate a tag" do
          put_auth tag_path(@deprecated_tag), @admin, params: { tag: { is_deprecated: false }}

          assert_redirected_to @deprecated_tag
          assert_equal(false, @deprecated_tag.reload.is_deprecated?)

          assert_equal(2, @deprecated_tag.versions.count)
          assert_nil(@deprecated_tag.first_version.updater)
          assert_equal(@admin, @deprecated_tag.last_version.updater)
          assert_equal(true, @deprecated_tag.first_version.is_deprecated)
          assert_equal(false, @deprecated_tag.last_version.is_deprecated)
        end

        should "not allow normal users to deprecate a tag" do
          put_auth tag_path(@nondeprecated_tag), @normal_user, params: { tag: { is_deprecated: true }}

          assert_response 403
          assert_equal(false, @nondeprecated_tag.reload.is_deprecated?)
        end

        should "not allow normal users to undeprecate a tag" do
          put_auth tag_path(@deprecated_tag), @normal_user, params: { tag: { is_deprecated: false }}

          assert_response 403
          assert_equal(true, @deprecated_tag.reload.is_deprecated?)
        end

        should "not allow deprecation of a tag with no wiki" do
          @tag_without_wiki = create(:tag, name: "no_wiki", category: Tag.categories.general, post_count: 0)
          put_auth tag_path(@tag_without_wiki), @user, params: { tag: { is_deprecated: true }}

          assert_response 403
          assert_equal(false, @tag_without_wiki.reload.is_deprecated?)
          assert_equal(0, @tag_without_wiki.versions.count)
        end

        should "not allow deprecation of a tag with a deleted wiki" do
          @tag_with_deleted_wiki = create(:tag, name: "deleted_wiki", category: Tag.categories.general, post_count: 0)
          create(:wiki_page, title: "no_wiki", body: "[[no_wiki]]", is_deleted: true)

          put_auth tag_path(@tag_with_deleted_wiki), @user, params: { tag: { is_deprecated: true }}

          assert_response 403
          assert_equal(false, @tag_with_deleted_wiki.reload.is_deprecated?)
          assert_equal(0, @tag_with_deleted_wiki.versions.count)
        end
      end

      should "show a tag's new category on its posts right away" do
        post = create(:post, tag_string: "bkub")

        get post_path(post, format: :json)
        assert_equal("bkub", response.parsed_body["tag_string_general"])

        put_auth tag_path(Tag.find_by!(name: "bkub"), format: :json), @user, params: { tag: { category: Tag.categories.artist }}
        assert_response :success

        get post_path(post, format: :json)
        assert_equal("bkub", response.parsed_body["tag_string_artist"])
        assert_equal("", response.parsed_body["tag_string_general"])
      end
    end
  end
end
