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
      should "render" do
        get tags_path
        assert_response :success
      end

      should "render for a sitemap" do
        get tags_path(format: :sitemap)
        assert_response :success
        assert_equal(Tag.count, response.parsed_body.css("urlset url loc").size)
      end

      should "order tags with the same post count by id" do
        tags = create_list(:tag, 3, category: Tag.categories.meta, post_count: 5)

        get tags_path(search: { id: tags.map(&:id).join(","), category: Tag.categories.meta, order: "count" }, format: :json)
        assert_response :success
        assert_equal(tags.map(&:id).sort.reverse, response.parsed_body.pluck("id"))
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

        should "render" do
          get tags_path
          assert_response :success
        end

        should respond_to_search.with { [@empty, @axe, @weapon, @vocaloid, @wokada, @hatsune_miku, @miku, @tag] }
        should respond_to_search(name_matches: "hatsune_miku").with { @hatsune_miku }
        should respond_to_search(name_normalize: "HATSUNE_MIKU  ").with { @hatsune_miku }
        should respond_to_search(name_or_alias_matches: "miku").with { [@hatsune_miku, @miku] }
        should respond_to_search(name_or_alias_matches: "*miku").with { [@hatsune_miku, @miku] }
        should respond_to_search(name_or_alias_matches: "miku", category: Tag.categories.character).with { [@hatsune_miku, @miku] }
        should respond_to_search(name_or_alias_matches: "miku", name: "miku").with { @miku }
        should respond_to_search(fuzzy_name_matches: "hatsune_mika", order: "similarity").with { @hatsune_miku }
        should respond_to_search(name: "empty", hide_empty: "true").with { [] }
        should respond_to_search(name: "empty", hide_empty: "false").with { [@empty] }
        should respond_to_search(name: "empty", is_empty: "true").with { [@empty] }
        should respond_to_search(name: "empty", is_empty: "false").with { [] }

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

      context "searching by name" do
        subject { Tag }

        should "treat backslashes literally when the search doesn't contain a '*' wildcard" do
          t1 = create(:tag, name: ":\\")    # the literal tag :\
          t2 = create(:tag, name: "\\\\//") # the literal tag \\//

          assert_search_equals([t1], name_or_alias_matches: ":\\")    # the literal tag :\
          assert_search_equals([t2], name_or_alias_matches: "\\\\//") # the literal tag \\//
          assert_search_equals([], name_or_alias_matches: ":\\\\")    # the literal tag :\\
        end
      end
    end

    context "show action" do
      should "render" do
        get tag_path(@tag)
        assert_response :success
      end

      should "find the tag by name" do
        tag = create(:tag, name: "fate/stay_night")
        get tag_path("fate/stay_night")

        assert_response :success
        assert_select "h1", text: "Tag: #{tag.name}"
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

      should "return 404 for a tag name that doesn't exist" do
        get tag_path("does_not_exist")
        assert_response 404
      end

      context "for a tooltip" do
        setup do
          BetaFeature.stubs(:release_stage).returns("testbooru")
        end

        should "return 404 if the tag tooltips beta feature is turned off" do
          cookies[:beta_feature_tag_tooltips] = "false"
          get tag_path(@tag.name, variant: "tooltip")

          assert_response 404
        end

        should "render the tag's wiki page excerpt" do
          create(:wiki_page, title: @tag.name, body: "A description of the tag.")

          get tag_path(@tag.name, variant: "tooltip")
          assert_response :success
          assert_select ".tag-tooltip-text p", "A description of the tag."
        end

        should "render for an empty tag" do
          tag = create(:tag, name: "empty_tag", post_count: 0)

          get tag_path(tag.name, variant: "tooltip")
          assert_response :success
          assert_select ".tag-tooltip-name", "empty tag"
        end

        should "render a message when the tag doesn't have a wiki page" do
          get tag_path(@tag.name, variant: "tooltip")
          assert_response :success
          assert_select ".tag-tooltip-text", /doesn't have a wiki page/
        end

        should "show when the tag is deprecated" do
          tag = create(:tag, name: "deprecated_tag", is_deprecated: true)

          get tag_path(tag.name, variant: "tooltip")
          assert_response :success
          assert_select ".fineprint", /This tag is deprecated/
        end

        should "show when the tag implies another tag" do
          implied = create(:tag, name: "implied_tag")
          create(:tag_implication, antecedent_name: @tag.name, consequent_name: implied.name)

          get tag_path(@tag.name, variant: "tooltip")
          assert_response :success
          assert_select ".fineprint", /This tag implicates implied_tag/
          assert_select ".fineprint a[data-tag-name=?]", implied.name
        end

        should "show a link to create a wiki page when there's none" do
          get_auth tag_path(@tag.name, variant: "tooltip"), @user
          assert_response :success
          assert_select ".tag-tooltip-edit[href=?]", new_wiki_page_path(wiki_page: { title: @tag.name })
          assert_select ".tag-tooltip-text a[href=?][rel=nofollow]", new_wiki_page_path(wiki_page: { title: @tag.name }), text: "Create one now"
        end

        should "not show a link to create a wiki page to anonymous users" do
          get tag_path(@tag.name, variant: "tooltip")
          assert_response :success
          assert_select ".tag-tooltip-edit", count: 0
          assert_select ".tag-tooltip-text a", count: 0
        end

        should "show a link to edit the existing deleted wiki page instead of creating a new one" do
          wiki_page = create(:wiki_page, title: @tag.name, body: "A description of the tag.", is_deleted: true)

          get_auth tag_path(@tag.name, variant: "tooltip"), @user
          assert_response :success
          assert_select ".tag-tooltip-edit[href=?]", edit_wiki_page_path(wiki_page)
          assert_select ".tag-tooltip-text", /This wiki page has been deleted/
        end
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
    end
  end
end
