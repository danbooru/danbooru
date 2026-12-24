require "test_helper"

class AutocompleteServiceTest < ActiveSupport::TestCase
  def autocomplete(query, type, **options)
    results = AutocompleteService.new(query, type, **options).autocomplete_results
    results.pluck(:value)
  end

  def assert_autocomplete_includes(expected_value, query, type, **options)
    assert_includes(autocomplete(query, type, **options), expected_value)
  end

  def assert_autocomplete_equals(expected_value, query, type, **options)
    assert_equal(expected_value, autocomplete(query, type, **options))
  end

  context "#autocomplete method" do
    should "show the shortest matching alias for tags that only match by alias" do
      create(:tag, name: "black_hair")
      create(:tag_alias, antecedent_name: "very_dark_hair", consequent_name: "black_hair")
      create(:tag_alias, antecedent_name: "dark_hair", consequent_name: "black_hair")
      create(:tag_alias, antecedent_name: "raven", consequent_name: "black_hair")

      assert_equal(["dark_hair"], AutocompleteService.new("dark", :tag).autocomplete_results.pluck(:antecedent))
      assert_equal(["very_dark_hair"], AutocompleteService.new("hair_very", :tag).autocomplete_results.pluck(:antecedent))
      assert_equal([nil], AutocompleteService.new("hair", :tag).autocomplete_results.pluck(:antecedent))
    end

    should "show the shortest matching alias for wildcard matches" do
      create(:tag, name: "black_hair")
      create(:tag_alias, antecedent_name: "dark_locks", consequent_name: "black_hair")
      create(:tag_alias, antecedent_name: "dark_hair", consequent_name: "black_hair")
      create(:tag_alias, antecedent_name: "dark_hairs", consequent_name: "black_hair")

      assert_equal(["dark_hair"], AutocompleteService.new("dark*", :tag).autocomplete_results.pluck(:antecedent))
    end

    should "sort wiki pages with the same post count by title" do
      create(:wiki_page, title: "help:delta")
      create(:wiki_page, title: "help:zeta")
      create(:wiki_page, title: "help:alpha")
      create(:wiki_page, title: "help:echo")
      create(:wiki_page, title: "help:beta")

      assert_autocomplete_equals(%w[help:alpha help:beta help:delta help:echo help:zeta], "help:", :wiki_page)
      assert_autocomplete_equals(%w[help:alpha help:beta], "help:", :wiki_page, limit: 2)
    end

    should "sort users with the same upload count by id" do
      user = create(:user, name: "altemp")
      create(:user, name: "alzeta")
      create(:user, name: "alalpha")
      user.update!(name: "albeta")

      assert_autocomplete_equals(%w[alalpha alzeta albeta], "al", :user)
      assert_autocomplete_equals(%w[alalpha alzeta], "al", :user, limit: 2)
    end

    should "sort tags with the same post count by name" do
      create(:tag, name: "blue_eyes", post_count: 10)
      create(:tag, name: "blue_dress", post_count: 10)
      create(:tag, name: "blue_car", post_count: 10)
      create(:wiki_page, title: "blue_eyes", other_names: ["青"])
      create(:wiki_page, title: "blue_dress", other_names: ["青"])
      create(:wiki_page, title: "blue_car", other_names: ["青"])

      assert_autocomplete_equals(%w[blue_car blue_dress blue_eyes], "blue*", :tag)
      assert_autocomplete_equals(%w[blue_car blue_dress], "blue*", :tag, limit: 2)
      assert_autocomplete_equals(%w[blue_car blue_dress blue_eyes], "/b", :tag)
      assert_autocomplete_equals(%w[blue_car blue_dress], "/b", :tag, limit: 2)
      assert_autocomplete_equals(%w[blue_car blue_dress blue_eyes], "青", :tag)
      assert_autocomplete_equals(%w[blue_car blue_dress], "青", :tag, limit: 2)
    end

    should "autocomplete artists" do
      create(:artist, name: "bkub")
      create(:artist, name: "bk_deleted", is_deleted: true)

      assert_autocomplete_equals(["bkub"], "bk", :artist)
    end

    should "autocomplete wiki pages" do
      create(:wiki_page, title: "help:home")
      create(:wiki_page, title: "help:deleted", is_deleted: true)

      assert_autocomplete_equals(["help:home"], "help", :wiki_page)
    end

    should "autocomplete users" do
      @user = create(:user, name: "fumimi")

      as(@user) do
        assert_autocomplete_includes("fumimi", "fu", :user)
        assert_autocomplete_includes("@fumimi", "fu", :mention)
        assert_autocomplete_includes("user:fumimi", "user:fu", :tag_query)
      end
    end

    should "autocomplete pools" do
      as(create(:user)) do
        create(:pool, name: "Disgustingly_Adorable")
        create(:pool, name: "Disgusting_Deleted_Pool", is_deleted: true)
      end

      assert_autocomplete_equals(["Disgustingly_Adorable"], "disgust", :pool)
      assert_autocomplete_includes("pool:Disgustingly_Adorable", "pool:disgust", :tag_query)
      assert_autocomplete_includes("pool:Disgustingly_Adorable", "-pool:disgust", :tag_query)
    end

    should "autocomplete favorite groups" do
      user = create(:user)
      create(:favorite_group, name: "Stuff", creator: user)

      assert_autocomplete_equals(["Stuff"], "stu", :favorite_group, current_user: user)
      assert_autocomplete_equals([], "stu", :favorite_group, current_user: User.anonymous)

      assert_autocomplete_equals(["favgroup:Stuff"], "favgroup:stu", :tag_query, current_user: user)
      assert_autocomplete_equals([], "favgroup:stu", :tag_query, current_user: User.anonymous)
    end

    should "autocomplete saved search labels" do
      user = create(:user)
      create(:saved_search, query: "bkub", labels: ["artists"], user: user)

      assert_autocomplete_equals(["artists"], "art", :saved_search_label, current_user: user)
      assert_autocomplete_equals([], "art", :saved_search_label, current_user: User.anonymous)

      assert_autocomplete_equals(["search:artists"], "search:art", :tag_query, current_user: user)
      assert_autocomplete_equals([], "search:art", :saved_search_label, current_user: User.anonymous)
    end

    should "autocomplete saved search labels with escaped wildcards" do
      user = create(:user)
      create(:saved_search, query: "bkub", labels: ['to*do', "todo_later", 'back\slash'], user: user)

      assert_autocomplete_equals(["to*do", "todo_later"], "to*", :saved_search_label, current_user: user)
      assert_autocomplete_equals(["to*do"], 'to\**', :saved_search_label, current_user: user)
      assert_autocomplete_equals(["to*do"], 'to\*do', :saved_search_label, current_user: user)
      assert_autocomplete_equals(['back\slash'], 'back\\\\*', :saved_search_label, current_user: user)
      assert_autocomplete_equals(['back\slash'], 'back\\', :saved_search_label, current_user: user)
    end

    should "autocomplete single tags" do
      create(:tag, name: "touhou")
      assert_autocomplete_includes("touhou", "tou", :tag)
    end

    should "clamp oversized autocomplete limits" do
      4.times { |i| create(:tag, name: "tag_#{i}") }

      results = AutocompleteService.new("tag_*", :tag, limit: 1_000_000, max_limit: 3).autocomplete_results
      assert_equal(3, results.size)
    end

    context "for a tag search" do
      should "autocomplete tags" do
        create(:tag, name: "touhou")

        assert_autocomplete_includes("touhou", "tou", :tag_query)
        assert_autocomplete_includes("touhou", "TOU", :tag_query)
      end

      context "for a tag abbreviation" do
        should "autocomplete abbreviations" do
          create(:tag, name: "mole", post_count: 150)
          create(:tag, name: "mole_under_eye", post_count: 100)
          create(:tag, name: "mole_under_mouth", post_count: 50)
          create(:tag, name: "x_x_x_x_x_x_x_x_x_x_x_x", post_count: 1)

          assert_autocomplete_equals(%w[mole mole_under_eye mole_under_mouth], "/m", :tag_query)
          assert_autocomplete_equals(%w[mole_under_eye mole_under_mouth], "/mu", :tag_query)
          assert_autocomplete_equals(%w[mole_under_mouth], "/mum", :tag_query)
          assert_autocomplete_equals(%w[mole_under_eye], "/mue", :tag_query)
          assert_autocomplete_equals(%w[mole_under_eye], "/*ue", :tag_query)
          assert_autocomplete_equals(%w[mole_under_eye], "/MUE", :tag_query)

          assert_autocomplete_equals([], "/xxxxxxxxxx", :tag_query)
          assert_autocomplete_equals([], "/_", :tag_query)
        end
      end

      should "autocomplete tags from wiki and artist other names" do
        create(:tag, name: "touhou")
        create(:tag, name: "bkub", category: Tag.categories.artist)
        create(:wiki_page, title: "touhou", other_names: %w[東方 东方 동방])
        create(:artist, name: "bkub", other_names: %w[大川ぶくぶ フミンバイン])
        create(:tag, name: "deleted_wiki", post_count: 1)
        create(:wiki_page, title: "deleted_wiki", other_names: %w[東方], is_deleted: true)

        assert_autocomplete_equals(["touhou"], "東", :tag_query)
        assert_autocomplete_equals(["touhou"], "东", :tag_query)
        assert_autocomplete_equals(["touhou"], "동", :tag_query)

        assert_autocomplete_equals([], "*東*", :tag_query)
        assert_autocomplete_equals([], "東*", :tag_query)
        assert_autocomplete_equals([], "*東", :tag_query)

        assert_autocomplete_equals([], "*方*", :tag_query)
        assert_autocomplete_equals([], "*方", :tag_query)
        assert_autocomplete_equals([], "方", :tag_query)

        assert_autocomplete_equals([], "*大*", :tag_query)
        assert_autocomplete_equals(["bkub"], "大", :tag_query)
        assert_autocomplete_equals([], "*大", :tag_query)

        assert_autocomplete_equals([], "*川*", :tag_query)
        assert_autocomplete_equals([], "*川", :tag_query)
        assert_autocomplete_equals([], "川", :tag_query)
      end

      should "order wiki and artist other name matches together by post count" do
        create(:tag, name: "touhou", post_count: 100)
        create(:tag, name: "zun", category: Tag.categories.artist, post_count: 50)
        create(:tag, name: "touhou_project", post_count: 200)
        create(:tag, name: "touhou_(empty)", post_count: 0)
        create(:wiki_page, title: "touhou", other_names: %w[東方])
        create(:artist, name: "zun", other_names: %w[東方ZUN])
        create(:wiki_page, title: "touhou_project", other_names: %w[東方Project])
        create(:wiki_page, title: "touhou_(empty)", other_names: %w[東方空])

        assert_autocomplete_equals(%w[touhou_project touhou zun], "東方", :tag_query)
      end

      should "autocomplete wildcard searches" do
        create(:tag, name: "mole", post_count: 150)
        create(:tag, name: "mole_under_eye", post_count: 100)
        create(:tag, name: "mole_under_mouth", post_count: 50)

        assert_autocomplete_equals(%w[mole mole_under_eye mole_under_mouth], "mole*", :tag_query)
        assert_autocomplete_equals(%w[mole_under_eye mole_under_mouth], "*under*", :tag_query)
        assert_autocomplete_equals(%w[mole_under_eye], "*eye", :tag_query)
      end

      should "rank exact matches below bigger tags if they have 100 posts or less" do
        create(:tag, name: "mole", post_count: 100)
        create(:tag, name: "mole_under_eye", post_count: 500)
        assert_autocomplete_equals(%w[mole_under_eye mole], "mole", :tag_query)

        Tag.find_by!(name: "mole").update!(post_count: 101)
        assert_autocomplete_equals(%w[mole mole_under_eye], "mole", :tag_query)
      end

      should "autocorrect misspelled tags" do
        create(:tag, name: "touhou")

        assert_autocomplete_equals(%w[touhou], "touhuo", :tag_query)
        assert_autocomplete_equals(%w[touhou], "touhuo*", :tag_query)
        assert_autocomplete_equals(%w[], ".....", :tag_query)
        assert_autocomplete_equals(%w[], "t___", :tag_query)
      end

      should "ignore unsupported metatags" do
        assert_autocomplete_equals([], "date:2020", :tag_query)
        assert_autocomplete_equals([], "score:20", :tag_query)
        assert_autocomplete_equals([], "favcount:>20", :tag_query)
        assert_autocomplete_equals([], "age:<1w", :tag_query)
        assert_autocomplete_equals([], "limit:200", :tag_query)
      end

      should "autocomplete static metatags" do
        assert_autocomplete_equals(["status:active"], "status:act", :tag_query)
        assert_autocomplete_equals(["parent:active"], "parent:act", :tag_query)
        assert_autocomplete_equals(["child:active"], "child:act", :tag_query)

        assert_autocomplete_equals(["rating:general"], "rating:g", :tag_query)
        assert_autocomplete_equals(["rating:sensitive"], "rating:s", :tag_query)
        assert_autocomplete_equals(["rating:questionable"], "rating:q", :tag_query)
        assert_autocomplete_equals(["rating:explicit"], "rating:e", :tag_query)

        assert_autocomplete_equals(["embedded:true"], "embedded:t", :tag_query)
        assert_autocomplete_equals(["embedded:false"], "embedded:f", :tag_query)

        assert_autocomplete_equals(["filetype:jpg"], "filetype:j", :tag_query)
        assert_autocomplete_equals(["filetype:png"], "filetype:p", :tag_query)
        assert_autocomplete_equals(["filetype:gif"], "filetype:g", :tag_query)
        assert_autocomplete_equals(["filetype:swf"], "filetype:s", :tag_query)
        assert_autocomplete_equals(["filetype:zip"], "filetype:z", :tag_query)
        assert_autocomplete_equals(["filetype:webm", "filetype:webp"], "filetype:w", :tag_query)
        assert_autocomplete_equals(["filetype:mp4"], "filetype:m", :tag_query)

        assert_autocomplete_equals(["commentary:true"], "commentary:tru", :tag_query)
        assert_autocomplete_equals(["commentary:false"], "commentary:fal", :tag_query)
        assert_autocomplete_equals(["commentary:translated"], "commentary:trans", :tag_query)
        assert_autocomplete_equals(["commentary:untranslated"], "commentary:untrans", :tag_query)

        assert_autocomplete_equals(["disapproved:breaks_rules"], "disapproved:break", :tag_query)
        assert_autocomplete_equals(["disapproved:poor_quality"], "disapproved:poor", :tag_query)
        assert_autocomplete_equals(["disapproved:disinterest"], "disapproved:dis", :tag_query)

        assert_autocomplete_equals(["order:score", "order:score_asc"], "order:sco", :tag_query)
      end

      should "match static metatags case-insensitively" do
        assert_autocomplete_equals(["rating:general"], "rating:G", :tag_query)
        assert_autocomplete_equals(["rating:sensitive"], "rating:S", :tag_query)
        assert_autocomplete_equals(["rating:questionable"], "rating:Q", :tag_query)
        assert_autocomplete_equals(["rating:explicit"], "rating:E", :tag_query)
      end

      should "ignore bogus tags" do
        assert_autocomplete_equals([], "x" * 200, :tag_query)
        assert_autocomplete_equals([], "http://www.google.com", :tag_query)
      end

      should "autocomplete tags that contain backslashes" do
        create(:tag, name: '\\\\//', post_count: 30) # the literal tag \\//
        create(:tag, name: '\\m/', post_count: 20)   # the literal tag \m/
        create(:tag, name: ":/", post_count: 10)
        create(:tag_alias, antecedent_name: ":\\", consequent_name: ":/")

        assert_autocomplete_equals(%w[\\\\// \\m/], "\\", :tag_query)
        assert_autocomplete_equals(%w[\\\\//], "\\\\//", :tag_query)

        assert_autocomplete_equals(%w[:/], ":\\", :tag_query)
        assert_autocomplete_equals(%w[:/], "*\\", :tag_query)
        assert_autocomplete_equals(%w[:/], "*\\\\", :tag_query)
        assert_autocomplete_equals(%w[], "*\\\\\\", :tag_query)
        assert_autocomplete_equals(%w[], "*\\*", :tag_query)

        assert_autocomplete_equals(%w[\\\\// \\m/ :/], "*\\\\*", :tag_query)
        assert_autocomplete_equals(%w[\\\\//], "*\\\\\\\\*", :tag_query)
      end
    end
  end

  context "#cache_publicly? method" do
    should "allow public caching when the results don't depend on the user" do
      assert_equal(true, AutocompleteService.new("touhou", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("*hair", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("or", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("order:", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("-rating:g", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("pool:x", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("ai:hair", :tag_query).cache_publicly?)
      assert_equal(true, AutocompleteService.new("unaliased:hair", :tag_query).cache_publicly?)
    end

    should "not complete private metatags when there's more than one metatag, since the results are publicly cached" do
      user = create(:gold_user, name: "alfred")
      create(:favorite_group, creator: user, name: "private_group", is_public: false)

      service = AutocompleteService.new("favgroup:private user:alf", :tag_query, current_user: user)
      assert_equal([], service.autocomplete_results)
      assert_equal(true, service.cache_publicly?)

      service = AutocompleteService.new("user:alf favgroup:private", :tag_query, current_user: user)
      assert_equal([], service.autocomplete_results)
      assert_equal(true, service.cache_publicly?)
    end

    should "not allow public caching when the results depend on the user" do
      assert_equal(false, AutocompleteService.new("user:a", :tag_query).cache_publicly?)
      assert_equal(false, AutocompleteService.new("USER:a", :tag_query).cache_publicly?)
      assert_equal(false, AutocompleteService.new("-fav:a", :tag_query).cache_publicly?)
      assert_equal(false, AutocompleteService.new("favgroup:a", :tag_query).cache_publicly?)
      assert_equal(false, AutocompleteService.new("search:a", :tag_query).cache_publicly?)
      assert_equal(false, AutocompleteService.new("*hair favgroup:a", :tag_query).cache_publicly?)

      assert_equal(false, AutocompleteService.new("a", :user).cache_publicly?)
      assert_equal(false, AutocompleteService.new("a", :mention).cache_publicly?)
      assert_equal(false, AutocompleteService.new("a", :favorite_group).cache_publicly?)
      assert_equal(false, AutocompleteService.new("a", :saved_search_label).cache_publicly?)
    end
  end
end
