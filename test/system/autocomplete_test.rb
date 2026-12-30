require "application_system_test_case"

class AutocompleteSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  def assert_search_autocomplete_results(values, text)
    visit_without_reloading posts_path
    assert_autocomplete_results(values, text, selector: "#tags")
  end

  def assert_metatag_autocomplete_results(values, metatag)
    results = values.map { |value| "#{metatag.downcase}:#{value}" }
    assert_search_autocomplete_results(results, "#{metatag}:")
  end

  context "Post Search autocomplete" do
    should "work for static metatags" do
      assert_metatag_autocomplete_results(%w[any none] + AutocompleteService::POST_STATUSES, "child")
      assert_metatag_autocomplete_results(%w[any none] + AutocompleteService::POST_STATUSES, "parent")
      assert_metatag_autocomplete_results(Post::RATINGS.values.map(&:downcase), "rating")
      assert_metatag_autocomplete_results(MediaAsset::FILE_TYPES, "filetype")
      assert_metatag_autocomplete_results(%w[any] + AutocompleteService::POST_STATUSES, "status")
      assert_metatag_autocomplete_results(PostDisapproval::REASONS, "disapproved")
    end

    should "work for username metatags" do
      %w[user approver commenter comm noter noteupdater artcomm upvote downvote fav ordvote ordfav appealer flagger].each do |metatag|
        assert_search_autocomplete_results(["#{metatag}:DanbooruBot"], "#{metatag}:Danbo")
        assert_search_autocomplete_results(["#{metatag}:DanbooruBot"], "-#{metatag}:Danbo")
      end
    end

    should "work for pool metatags" do
      @user = create(:user)
      as(@user) { create(:pool, name: "Cute") }
      as(@user) { create(:post, tag_string: "pool:Cute") }

      assert_search_autocomplete_results(["pool:Cute"], "pool:c")
      assert_search_autocomplete_results(["pool:Cute"], "pool:cute")
      assert_search_autocomplete_results(["pool:Cute"], "pool:CUTE")
      assert_search_autocomplete_results(["pool:Cute"], "POOL:cute")
      assert_search_autocomplete_results(["pool:Cute"], "pool:*ute")
      assert_search_autocomplete_results(["pool:Cute"], "-pool:cute")
      assert_search_autocomplete_results(["pool:Cute"], "~pool:cute")

      assert_search_autocomplete_results(["ordpool:Cute"], "ordpool:cute")
      assert_search_autocomplete_results(["ordpool:Cute"], "ORDPOOL:cute")
    end

    should "work for regular tags" do
      create(:tag, name: "bkub", post_count: 42)

      assert_search_autocomplete_results(["bkub"], "b")
      assert_search_autocomplete_results(["bkub"], "bkub")
      assert_search_autocomplete_results(["bkub"], "BKUB")
      assert_search_autocomplete_results(["bkub"], " bkub")
      assert_search_autocomplete_results(["bkub"], "one two bkub")

      assert_search_autocomplete_results(["bkub"], "-bkub")
      assert_search_autocomplete_results(["bkub"], "~bkub")
      assert_search_autocomplete_results(["bkub"], "-BKUB")
      assert_search_autocomplete_results(["bkub"], "~BKUB")

      assert_search_autocomplete_results(["bkub"], "art:bkub")
      assert_search_autocomplete_results(["bkub"], "copy:bkub")
      assert_search_autocomplete_results(["bkub"], "char:bkub")
      assert_search_autocomplete_results(["bkub"], "gen:bkub")
      assert_search_autocomplete_results(["bkub"], "meta:bkub")

      assert_search_autocomplete_results(["bkub"], "b*")
      assert_search_autocomplete_results(["bkub"], "B*")
      assert_search_autocomplete_results(["bkub"], "*b")
      assert_search_autocomplete_results(["bkub"], "*bkub*")

      assert_search_autocomplete_results([], " ")
      assert_search_autocomplete_results([], "one")
      assert_search_autocomplete_results([], "one two")
    end

    should "not complete tags after a space" do
      create(:tag, name: "bkub", post_count: 42)
      assert_search_autocomplete_results([], "bkub ")
    end

    should "complete tags when the caret is in the middle of a word, even after a wildcard search" do
      create(:tag, name: "hatsune_miku", post_count: 42)
      create(:tag, name: "hatsune_miku_(append)", post_count: 42)
      visit_without_reloading posts_path

      field = autocomplete("#tags", "long_hair hatmiku")
      field.send_keys(:left, :left, :left, :left, "s") # "long_hair hats|miku"

      assert_selector "ul.ui-autocomplete li", count: 2
      assert_selector "li[data-autocomplete-value='hatsune_miku']", count: 1
      assert_selector "li[data-autocomplete-value='hatsune_miku_(append)']", count: 1

      field = autocomplete("#tags", "*_hair hatmiku")
      field.send_keys(:left, :left, :left, :left, "s") # "*_hair hats|miku"

      assert_selector "ul.ui-autocomplete li", count: 2
      assert_selector "li[data-autocomplete-value='hatsune_miku']", count: 1
      assert_selector "li[data-autocomplete-value='hatsune_miku_(append)']", count: 1
    end

    should "correct invalid operator combinations" do
      create(:tag, name: "bkub", post_count: 42)

      assert_search_autocomplete_results(["bkub"], "foo ---bkub")
      assert_search_autocomplete_results(["bkub"], "foo ~~~bkub")

      assert_search_autocomplete_results(["rating:sensitive"], "--rating:s")
      assert_search_autocomplete_results(["rating:sensitive"], "-~rating:s")
      assert_search_autocomplete_results(["rating:sensitive"], "~-rating:s")
      assert_search_autocomplete_results(["rating:sensitive"], "~~rating:s")
      assert_search_autocomplete_results(["rating:sensitive"], "---rating:s")
      assert_search_autocomplete_results(["rating:sensitive"], "~~~rating:s")
    end

    should "delete the slash when ctrl+backspacing a slash abbreviation" do
      visit posts_path
      field = find("#tags")

      field.set("asdf /foo")
      field.send_keys([:control, :backspace])
      assert_equal "asdf ", field.value

      field.set("/foo")
      field.send_keys([:control, :backspace])
      assert_equal "", field.value

      field.set("foo/bar")
      field.send_keys([:control, :backspace])
      assert_equal "foo/", field.value
    end

    should "complete the first suggestion with tab" do
      create(:tag, name: "bkub", post_count: 42)
      visit posts_path
      field = autocomplete("#tags", "b")
      assert_selector "li[data-autocomplete-value='bkub']", visible: true

      field.send_keys(:tab)

      assert_equal "bkub ", field.value
      assert_no_selector "ul.ui-autocomplete", visible: true
    end

    should "insert the highlighted completion when Enter is pressed" do
      create(:tag, name: "bkub", post_count: 42)
      visit posts_path
      field = autocomplete("#tags", "bk")

      # Wait for the search for the first letter to finish, so it doesn't replace the highlighted completion.
      assert_not_matches_css field, ".ui-autocomplete-loading"
      assert_selector "li[data-autocomplete-value='bkub']", visible: true

      field.send_keys(:down)
      field.send_keys(:enter)

      assert_equal "bkub ", field.value
    end

    should "submit the search with ctrl+enter when suggestions are open but none is highlighted" do
      create(:tag, name: "bkub", post_count: 42)
      visit posts_path
      field = autocomplete("#tags", "bku")
      assert_selector "li[data-autocomplete-value='bkub']", visible: true

      field.send_keys([:control, :enter])

      assert_current_path(/tags=bku(&|\z)/, url: true)
    end

    should "move the cursor and selection by word with ctrl and the arrow keys" do
      visit posts_path
      field = find("#tags")
      field.set("one two three")

      field.send_keys([:control, :left])
      assert_equal 8, field.evaluate_script("this.selectionStart")

      field.send_keys([:control, :right])
      assert_equal 13, field.evaluate_script("this.selectionStart")

      field.send_keys([:control, :shift, :left])
      assert_equal [8, 13], field.evaluate_script("[this.selectionStart, this.selectionEnd]")

      field.evaluate_script("this.setSelectionRange(0, 0)")
      field.send_keys([:control, :shift, :right])
      assert_equal [0, 4], field.evaluate_script("[this.selectionStart, this.selectionEnd]")
    end

    should "undo and redo edits with ctrl+z and ctrl+shift+z" do
      visit posts_path
      field = find("#tags")
      field.send_keys("one")

      field.send_keys([:control, "z"])
      assert_equal "", field.value

      field.send_keys([:control, :shift, "z"])
      assert_equal "one", field.value
    end

    should "undo and redo edits with cmd+z and cmd+shift+z on macOS" do
      emulate_mac
      visit posts_path
      field = find("#tags")
      field.send_keys("one")

      field.send_keys([:meta, "z"])
      assert_equal "", field.value

      field.send_keys([:meta, :shift, "z"])
      assert_equal "one", field.value
    end

    should "undo and redo picking a completion" do
      create(:tag, name: "1girl", post_count: 42)
      visit posts_path
      assert_clicked_autocomplete_equals("1girl ", "1gi")
      field = find("#tags")

      field.send_keys([mod_key, "z"])
      assert_equal "1gi", field.value

      field.send_keys([mod_key, :shift, "z"])
      assert_equal "1girl ", field.value
    end

    should "insert completions on click" do
      visit posts_path

      create(:tag, name: "bkub", post_count: 42)
      assert_clicked_autocomplete_equals("bkub ", "b")
      assert_clicked_autocomplete_equals("-bkub ", "-b")
      assert_clicked_autocomplete_equals("~bkub ", "~b")
      assert_clicked_autocomplete_equals("tag bkub ", "tag b")
      assert_clicked_autocomplete_equals("tag char:bkub ", "tag char:b")

      assert_clicked_autocomplete_equals("rating:sensitive ", "rating:s")
      assert_clicked_autocomplete_equals("-rating:sensitive ", "-rating:s")
      assert_clicked_autocomplete_equals("tag rating:sensitive ", "tag rating:s")
    end

    should "let the browser handle alt+clicks on completions" do
      create(:tag, name: "bkub", post_count: 42)
      create(:wiki_page, title: "bkub")

      [[posts_path, "#tags"], [wiki_pages_path, "[data-autocomplete='wiki-page']"]].each do |path, selector|
        visit path
        # Record whether our click handler canceled the click, then cancel it, since browsers do different things with it.
        page.execute_script("window.addEventListener('click', e => { window.clickCanceled = e.defaultPrevented; e.preventDefault(); })")
        field = first(selector)
        field.send_keys("bk")
        find(".ui-autocomplete a", text: "bkub").click(:alt)

        assert_equal false, page.evaluate_script("window.clickCanceled")
        assert_equal "bk", field.value
      end
    end
  end

  context "DText autocomplete" do
    setup do
      fast_signin create(:user, name: "oneuser")
      create(:tag, name: "1girl", post_count: 42)

      visit new_forum_topic_path
      @selector = "#new_forum_topic textarea.dtext"
    end

    should "work for tags" do
      assert_clicked_autocomplete_equals("[[1girl]] ", "[[1g", selector: @selector)
    end

    should "keep the capitals and underscores that were typed when completing a tag" do
      create(:tag, name: "long_hair", post_count: 42)

      assert_clicked_autocomplete_equals("[[Long hair]] ", "[[Long h", selector: @selector)
      assert_clicked_autocomplete_equals("[[Long_hair]] ", "[[Long_h", selector: @selector)
    end

    should "work for mentions" do
      assert_autocomplete_results(["@oneuser"], "@o", selector: @selector)
      assert_autocomplete_results(["@oneuser"], "@oneuser", selector: @selector)
      assert_autocomplete_results(["@oneuser"], "@ONEUSER", selector: @selector)
      assert_autocomplete_results(["@oneuser"], "one two @oneuser", selector: @selector)
    end

    should "work for searches" do
      create(:tag, name: "solo", post_count: 43)
      assert_clicked_autocomplete_equals("{{1girl solo}} ", "{{1girl so", selector: @selector)
    end

    should "complete the last tag of a closed search link" do
      field = find(@selector)
      field.set("{{solo 1gi}}")
      field.evaluate_script("this.setSelectionRange(10, 10)")
      field.send_keys("r") # "{{solo 1gir|}}"
      assert_selector "ul.ui-autocomplete li[data-autocomplete-value='1girl']"

      field.send_keys(:tab)
      assert_equal "{{solo 1girl}} ", field.value
    end

    should "work for emojis" do
      assert_no_navigation { assert_clicked_autocomplete_equals(":smile: ", ":smi", selector: @selector) }
    end

    should "not reopen the autocomplete menu when navigating with the keyboard" do
      field = autocomplete(@selector, "[[1g")
      assert_selector "ul.ui-autocomplete li[data-autocomplete-value='1girl']", visible: true

      [:left, :right, :home, :end].each do |key|
        page.execute_script("$(arguments[0]).autocomplete('close')", field)
        assert_no_selector "ul.ui-autocomplete", visible: true

        field.send_keys(key)
        page.evaluate_async_script("setTimeout(arguments[0], 100)")

        assert_no_selector "ul.ui-autocomplete", visible: true
      end
    end

    should "work in inline editors" do
      fast_signin create(:moderator_user), reauthenticate: true
      visit new_ban_path
      selector = "input#ban_reason"

      assert_clicked_autocomplete_equals("[[1girl]] ", "[[1g", selector: selector)
      assert_autocomplete_results(["@oneuser"], "spam @o", selector: selector)

      input_box = find(selector).native.bounding_box
      menu_box = find("ul.ui-autocomplete").native.bounding_box
      assert_in_delta input_box["y"] + input_box["height"], menu_box["y"], 1, "the menu should open right below the input"
      assert_in_delta input_box["x"], menu_box["x"], 1, "the menu should line up with the left edge of the input"
    end

    should "preserve tag prefixes when a completion is inserted" do
      assert_clicked_autocomplete_equals("{{1girl}} ", "{{1gi", selector: @selector)
      assert_clicked_autocomplete_equals("{{-1girl}} ", "{{-1gi", selector: @selector)
      assert_clicked_autocomplete_equals("{{~1girl}} ", "{{~1gi", selector: @selector)
    end
  end
end
