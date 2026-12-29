require "application_system_test_case"
require "vips"

class ColoredTagInputSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  def overlay
    ".colored-tag-input-overlay"
  end

  # Check that the overlay has the same position, size, and scroll position as the tag box, and wraps its text at the
  # same places (so it has the same scroll height).
  def assert_overlay_matches_textarea
    # Capybara only retries StandardErrors, and Minitest::Assertion isn't one, so raise ExpectationNotMet instead.
    textarea, overlay = page.document.synchronize do
      textarea, overlay = page.evaluate_script(<<~JS)
        [document.querySelector("#post_tag_string"), document.querySelector(".colored-tag-input-overlay")].map(element => {
          let { top, left, width, height } = element.getBoundingClientRect();
          return [top, left, width, height, element.scrollTop, element.scrollHeight];
        })
      JS

      textarea == overlay or raise Capybara::ExpectationNotMet, "The overlay #{overlay} doesn't match the tag box #{textarea}"
      [textarea, overlay]
    end

    assert_equal textarea, overlay
  end

  # Check which parts of the tag box's text are colored, by the name of their highlight in colored_tag_input.css. Fails
  # if anything else is colored.
  # @rbs **expected: Array[String] -- The colored text, e.g. `"tag-type-1": ["bkub"]`.
  def assert_tag_colors(wait: Capybara.default_max_wait_time, **expected)
    colors = page.document.synchronize(wait) do
      colors = page.evaluate_script(<<~JS)
        (() => {
          let overlay = document.querySelector(".colored-tag-input-overlay");
          let colors = [...CSS.highlights].map(([name, highlight]) => {
            let ranges = [...highlight].filter(range => overlay.contains(range.startContainer));
            return [name, ranges.map(range => range.startContainer.data.slice(range.startOffset, range.endOffset))];
          });
          return Object.fromEntries(colors.filter(([, texts]) => texts.length > 0));
        })()
      JS

      colors == expected.stringify_keys or raise Capybara::ExpectationNotMet, "Expected the colored tags to be #{expected}, but they were #{colors}"
      colors
    end

    assert_equal expected.stringify_keys, colors
  end

  # Check that the text is really drawn in color. Black text has slightly colored edges in Chrome, from subpixel
  # antialiasing, so only count strong colors.
  def assert_colors_drawn
    colorfulness = page.document.synchronize do
      png = page.driver.with_playwright_page { |playwright_page| playwright_page.locator(".colored-tag-input").screenshot }
      image = Vips::Image.new_from_buffer(png, "")
      image = image.crop(4, 4, image.width - 24, image.height - 24) # Leave out the border and the resize handle.
      red, green, blue = image.bandsplit
      colorfulness = [(red - green).abs.max, (green - blue).abs.max].max

      colorfulness > 120 or raise Capybara::ExpectationNotMet, "The tags weren't drawn in color"
      colorfulness
    end

    assert_operator colorfulness, :>, 120
  end

  # Replace the tag box's text at once, like pasting it. Faster than `fill_in`, which types each character.
  # @rbs return: Integer -- The number of tag lookups started by pasting. Lookups start as soon as the text changes, so
  #   this is 0 if pasting didn't start one.
  def paste_tags(text)
    page.evaluate_script(<<~JS, text)
      (text => {
        let lookups = 0;
        $(document).on("ajaxSend.paste-tags", (event, xhr, options) => { lookups += options.url.startsWith("/tags.json") ? 1 : 0; });

        let textarea = document.querySelector("#post_tag_string");
        textarea.focus();
        textarea.value = text;
        textarea.dispatchEvent(new Event("input"));

        $(document).off("ajaxSend.paste-tags");
        return lookups;
      })(arguments[0])
    JS
  end

  # The decoded URLs of the /tags.json requests made after this is called.
  def record_tag_lookups #: Array[String]
    urls = []
    page.driver.with_playwright_page do |playwright_page|
      playwright_page.on("request", ->(request) { urls << CGI.unescape(request.url) if request.url.include?("/tags.json") })
    end
    urls
  end

  setup do
    create(:tag, name: "hatsune_miku", category: Tag.categories.character)
    create(:tag, name: "bkub", category: Tag.categories.artist, post_count: 42)
    create(:tag, name: "old_tag", post_count: 1, is_deprecated: true)
    @user = create(:user, favorite_tags: "1girl", created_at: 1.month.ago)
    set_beta_feature("colored_tag_input", true)
  end

  context "On the post page" do
    setup do
      @post = create(:post, tag_string: "hatsune_miku 1girl", source: "")
      fast_signin @user
      @lookups = record_tag_lookups
      visit post_path(@post)
      find("#post-edit-link").click
    end

    should "color the post's existing tags by category without looking them up" do
      assert_tag_colors("tag-type-4": ["hatsune_miku"], "tag-type-0": ["1girl"])
      assert_empty @lookups
    end

    should "color newly typed tags by category, in any case" do
      paste_tags("Hatsune_Miku -BKUB nonexistent_tag ")

      assert_tag_colors("tag-type-4": ["Hatsune_Miku"], "tag-type-1": ["BKUB"])
      assert_selector overlay, text: "Hatsune_Miku -BKUB nonexistent_tag"
    end

    should "color category prefixes in any case by the category they set, and tags by their current category" do
      paste_tags("char:bkub ART:new_tag ")

      assert_tag_colors("tag-type-4": ["char:"], "tag-type-1": ["bkub", "ART:"])
      assert_selector overlay, text: "char:bkub ART:new_tag"
    end

    should "not look up the word being typed until the caret leaves it" do
      paste_tags("bkub hatsu")

      assert_tag_colors("tag-type-1": ["bkub"])
      assert(@lookups.none? { |url| url.include?("hatsu") })

      # Moving the caret out of the word triggers `selectionchange` without blurring.
      page.execute_script("document.querySelector('#post_tag_string').setSelectionRange(0, 0)")
      page.document.synchronize { @lookups.any? { |url| url.include?("hatsu") } or raise Capybara::ExpectationNotMet, "hatsu wasn't looked up" }

      # Blurring also finishes the word under the caret.
      paste_tags("bkub mikuu")
      assert(@lookups.none? { |url| url.include?("mikuu") })

      page.execute_script("document.querySelector('#post_tag_string').blur()")
      page.document.synchronize { @lookups.any? { |url| url.include?("mikuu") } or raise Capybara::ExpectationNotMet, "mikuu wasn't looked up" }
    end

    should "leave the tags uncolored when looking them up fails, without looking them up again" do
      stub_browser_request("**/tags.json*", status: 500, body: "error")
      paste_tags("bkub ")
      page.document.synchronize { @lookups.any? or raise Capybara::ExpectationNotMet, "The tags weren't looked up" }

      find_field("post_tag_string").send_keys("1girl ")
      assert_tag_colors("tag-type-0": ["1girl"])
      assert_equal 1, @lookups.size
    end

    should "leave category prefixes uncolored when they don't set the category" do
      paste_tags("-char:bkub ~char:bkub (char:bkub art: ")

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_selector overlay, text: "-char:bkub ~char:bkub (char:bkub art:"
    end

    should "leave empty non-aliased tags uncolored" do
      create(:tag, name: "empty_typo", category: Tag.categories.general, post_count: 0)
      paste_tags("empty_typo bkub ")

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_selector overlay, text: "empty_typo bkub"
    end

    should "strike through newly typed deprecated tags" do
      paste_tags("old_tag hatsune_miku ")

      assert_tag_colors("deprecated-tag-type-0": ["old_tag"], "tag-type-4": ["hatsune_miku"])
      assert_match(/line-through/, page.evaluate_script("getComputedStyle(document.querySelector('.colored-tag-input-overlay'), '::highlight(deprecated-tag-type-0)').textDecoration"))
    end

    should "strike through the post's existing deprecated tags without looking them up" do
      post = create(:post, tag_string: "legacy_tag", source: "")
      Tag.find_by_name("legacy_tag").update!(is_deprecated: true, updater: @user)
      visit post_path(post)
      find("#post-edit-link").click

      assert_tag_colors("deprecated-tag-type-0": ["legacy_tag"])
      assert_empty @lookups
    end

    should "color tags that come after many long nonexistent tags" do
      junk = Array.new(60) { |i| "#{i}_" + ("a" * 160) }
      paste_tags("#{junk.join(" ")} bkub ")

      assert_tag_colors("tag-type-1": ["bkub"], "wait": 10)
    end

    should "leave metatags uncolored without looking them up" do
      text = 'rating:s parent:123 -pool:foo pool:"my bkub pool" pool:\'single bkub\' pool:"escaped \\"bkub\\" quote" source:https://example.com pool:"unclosed bkub '
      paste_tags(text)

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_selector overlay, text: text.strip
      assert_not_empty @lookups
      assert(@lookups.none? { |url| url.match?(/rating:|parent:|pool:|source:/) })
    end

    should "not look up non-ASCII or overlong words" do
      paste_tags("ünïcödé #{"a" * 171} bkub ")

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_not_empty @lookups
      assert(@lookups.none? { |url| url.match?(/ünïcödé|aaa/) })
    end

    should "not look up the same tags again when they're pasted again" do
      paste_tags("bkub nonexistent_tag rating:s ")
      assert_tag_colors("tag-type-1": ["bkub"])

      assert_equal 0, paste_tags("bkub nonexistent_tag rating:s bkub nonexistent_tag ")
      assert_equal 0, paste_tags("-bkub art:bkub -art:bkub BKUB -nonexistent_tag NONEXISTENT_TAG RATING:S ")
      assert_equal 1, @lookups.size
    end

    should "stop looking up tags after looking up too many" do
      paste_tags("bkub #{Array.new(1_000) { |i| "n_#{i}" }.join(" ")}")
      assert_tag_colors("tag-type-1": ["bkub"])

      assert_equal 200, @lookups.sum { |url| url[/search\[name_space\]=([^&]*)/, 1].split.size }
      assert_equal 0, paste_tags("bkub new_tag #{Array.new(1_000) { |i| "n_#{i}" }.join(" ")}")
    end

    should "color aliases by the category of the tag they're aliased to" do
      create(:tag, name: "miku", category: Tag.categories.general)
      create(:tag_alias, antecedent_name: "miku", consequent_name: "hatsune_miku")
      create(:tag, name: "old_alias", category: Tag.categories.general)
      create(:tag_alias, antecedent_name: "old_alias", consequent_name: "old_tag")
      paste_tags("miku old_alias ")

      assert_tag_colors("tag-type-4": ["miku"], "deprecated-tag-type-0": ["old_alias"])
    end

    should "turn off for text with more words than a post can have tags, without looking them up" do
      assert_equal 0, paste_tags(Array.new(1_251) { |i| "n_#{i}" }.join(" "))
      assert_selector ".colored-tag-input.colored-tag-input-disabled"
      assert_hidden overlay
      assert_not_equal "rgba(0, 0, 0, 0)", page.evaluate_script("getComputedStyle(document.querySelector('#post_tag_string')).color")

      paste_tags("bkub " * 1_250)
      assert_no_selector ".colored-tag-input-disabled"
      assert_tag_colors("tag-type-1": ["bkub"] * 1_250)

      assert_equal 0, paste_tags("a" * 50_001)
      assert_selector ".colored-tag-input.colored-tag-input-disabled"
      assert_hidden overlay
    end

    should "show the plain tag box in forced colors mode" do
      page.driver.with_playwright_page { |playwright_page| playwright_page.emulate_media(forcedColors: "active") }

      assert_hidden overlay
      assert_not_equal "rgba(0, 0, 0, 0)", page.evaluate_script("getComputedStyle(document.querySelector('#post_tag_string')).color")
    end

    should "show the plain tag box in browsers that don't support highlights" do
      page.driver.with_playwright_page { |playwright_page| playwright_page.add_init_script(script: "delete CSS.highlights; delete Object.getPrototypeOf(CSS).highlights;") }
      visit post_path(@post)
      find("#post-edit-link").click
      assert_equal false, page.evaluate_script("'highlights' in CSS")

      assert_field "post_tag_string", with: /hatsune_miku/
      assert_hidden overlay
      assert_not_equal "rgba(0, 0, 0, 0)", page.evaluate_script("getComputedStyle(document.querySelector('#post_tag_string')).color")
    end

    should "show HTML as plain text" do
      paste_tags("<b>bold</b> bkub ")

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_no_selector "#{overlay} b"
      assert_selector overlay, text: "<b>bold</b>"
    end

    should "show the selected text in the normal selection colors" do
      textarea_selection = page.evaluate_script("getComputedStyle(document.querySelector('#post_tag_string'), '::selection').color")
      page_selection = page.evaluate_script("getComputedStyle(document.body, '::selection').color")

      assert_equal page_selection, textarea_selection
      assert_not_equal "rgba(0, 0, 0, 0)", textarea_selection
    end

    # Headless Chrome hides scrollbars, so this can't check that the text wraps the same when the scrollbar appears.
    should "match the tag box's position, size, scroll position, and line wrapping" do
      lines = Array.new(300) { |i| "tag_#{i}" }.each_slice(20).map { |tags| tags.join(" ") }
      paste_tags("#{lines.join("\n")}\n")
      page.execute_script(<<~JS)
        let textarea = document.querySelector("#post_tag_string");
        let wrapper = document.querySelector(".colored-tag-input");
        wrapper.style.marginTop = "0.5px";
        wrapper.style.width = "300.5px";
        textarea.scrollTop = textarea.scrollHeight;
        textarea.dispatchEvent(new Event("scroll"));
      JS

      assert_operator page.evaluate_script("document.querySelector('#post_tag_string').scrollTop"), :>, 0
      assert_overlay_matches_textarea
    end

    should "wrap a long list of colored tags at the same places as the tag box at any width" do
      tags = %w[
        2boys belt black_belt black_jacket black_necktie black_pants black_suit brothers closed_mouth collared_shirt
        commentary_request couch elbow_rest figure_four_sitting full_body jacket kagurabachi long_sleeves
        looking_at_viewer lossy-lossless male_focus miri_(xxxmirink) misaka_ibuki misaka_natsuki_(kagurabachi)
        multiple_boys necktie on_couch open_mouth pant_suit pants scar scar_on_face scar_on_nose shirt short_hair siblings
        sitting smile spiked_hair stitched suit suit_jacket white_hair white_shirt
      ]
      visit post_path(create(:post, tag_string: tags.join(" "), source: ""))
      find("#post-edit-link").click
      assert_tag_colors("tag-type-0": tags)

      mismatched_widths = page.evaluate_script(<<~JS)
        (() => {
          let textarea = document.querySelector("#post_tag_string");
          let overlay = document.querySelector(".colored-tag-input-overlay");
          let wrapper = document.querySelector(".colored-tag-input");
          let widths = [];
          wrapper.style.height = "20px";

          for (let width = 300; width < 600; width += 1/8) {
            wrapper.style.width = `${width}px`;
            if (textarea.scrollHeight !== overlay.scrollHeight) {
              widths.push(width);
            }
          }

          return widths;
        })()
      JS

      assert_empty mismatched_widths
    end

    should "keep the text lined up when the tag box is resized while scrolled" do
      paste_tags(Array.new(300) { |i| "some_tag_#{i}" }.join(" "))
      scroll_tops = page.evaluate_async_script(<<~JS)
        let done = arguments[0];
        let textarea = document.querySelector("#post_tag_string");
        let overlay = document.querySelector(".colored-tag-input-overlay");
        let frames = () => new Promise(resolve => requestAnimationFrame(() => setTimeout(resolve, 100)));

        (async () => {
          textarea.scrollTop = textarea.scrollHeight / 2;
          await frames();
          document.querySelector(".colored-tag-input").style.width = "400px";
          await frames();
          done([textarea.scrollTop, overlay.scrollTop]);
        })();
      JS

      assert_operator scroll_tops.first, :>, 0
      assert_equal scroll_tops.first, scroll_tops.last
    end

    should "resize the tag box and the overlay together when dragging the resize handle" do
      skip "Playwright's WebKit can't drag resize handles" if browser_name == "Webkit"

      find("#post_tag_string").scroll_to(:center)
      size = -> { page.evaluate_script("(r => [r.width, r.height])(document.querySelector('#post_tag_string').getBoundingClientRect())") }
      width, height = size.call

      page.driver.with_playwright_page do |playwright_page|
        box = playwright_page.locator(".colored-tag-input").bounding_box
        x, y = box["x"] + box["width"] - 5, box["y"] + box["height"] - 5
        playwright_page.mouse.move(x, y)
        playwright_page.mouse.down
        playwright_page.mouse.move(x - 200, y - 50, steps: 5)
        playwright_page.mouse.up
      end

      new_width, new_height = size.call
      assert_in_delta width - 200, new_width, 2
      assert_in_delta height - 50, new_height, 2
      assert_overlay_matches_textarea
    end

    should "wrap the text at the same place as the tag box after deleting part of a wrapped word" do
      paste_tags("aaaa bbbb cccc ")
      page.execute_script(<<~JS)
        let wrapper = document.querySelector(".colored-tag-input");
        wrapper.style.width = "300px";
        wrapper.style.height = "20px";
      JS

      field = find_field("post_tag_string")
      field.send_keys("x" * 40)
      field.send_keys(*([:backspace] * 35))

      assert_field "post_tag_string", with: "aaaa bbbb cccc xxxxx"
      assert_overlay_matches_textarea
    end

    should "not add a tab stop when the text is long enough to scroll" do
      paste_tags("bkub\n" * 100)
      assert_overlay_matches_textarea

      find_field("post_tag_string").send_keys(%i[shift tab])
      assert_equal false, page.evaluate_script("document.activeElement.matches('.colored-tag-input-overlay')")
    end

    should "keep the tags colored when the edit dialog is opened" do
      assert_tag_colors("tag-type-4": ["hatsune_miku"], "tag-type-0": ["1girl"])
      assert_colors_drawn
      find("#open-edit-dialog").click

      assert_selector "#edit-dialog #{overlay}"
      assert_tag_colors("tag-type-4": ["hatsune_miku"], "tag-type-0": ["1girl"])
      find("#edit-dialog").hover # The dialog is faded when the mouse isn't over it.
      assert_colors_drawn
    end

    should "color tags in the edit dialog" do
      find("#open-edit-dialog").click
      paste_tags("bkub ")

      assert_selector "#edit-dialog #{overlay}"
      assert_tag_colors("tag-type-1": ["bkub"])
      assert_overlay_matches_textarea
    end
  end

  context "On the upload page" do
    setup do
      create(:tag, name: "1girl")
      fast_signin @user
      @upload = create(:completed_file_upload, uploader: @user)
      @lookups = record_tag_lookups
      visit upload_path(@upload)
    end

    should "color tags picked from autocomplete without looking them up" do
      autocomplete("#post_tag_string", "bku")
      find("ul.ui-autocomplete li[data-autocomplete-value='bkub']").click
      find_field("post_tag_string").send_keys("old_t")
      find("ul.ui-autocomplete li[data-autocomplete-value='old_tag']").click

      assert_tag_colors("tag-type-1": ["bkub"], "deprecated-tag-type-0": ["old_tag"])
      assert_empty @lookups
    end

    should "color tags and aliases shown in autocomplete without looking them up, even if not selected" do
      create(:tag, name: "miku_chan", category: Tag.categories.general, post_count: 0)
      create(:tag_alias, antecedent_name: "miku_chan", consequent_name: "hatsune_miku")

      autocomplete("#post_tag_string", "bkub")
      assert_selector "ul.ui-autocomplete li[data-autocomplete-value='bkub']"
      find_field("post_tag_string").send_keys(" miku_chan")
      assert_selector "ul.ui-autocomplete li[data-autocomplete-value='hatsune_miku']"
      find_field("post_tag_string").send_keys(" ")

      assert_tag_colors("tag-type-1": ["bkub"], "tag-type-4": ["miku_chan"])
      assert_empty @lookups
    end

    should "not look up metatags picked from autocomplete" do
      autocomplete("#post_tag_string", "rating:g")
      find("ul.ui-autocomplete li[data-autocomplete-value='rating:general']").click
      find_field("post_tag_string").send_keys("ai:bku")
      find("ul.ui-autocomplete li[data-autocomplete-value='ai:bkub']").click
      paste_tags("#{find_field("post_tag_string").value}bkub ")

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_not_empty @lookups
      assert(@lookups.none? { |url| url.include?("rating") || url.include?("ai:") })
    end

    should "color tags added from the related tags without looking them up" do
      find("#related-tags-container .frequent-related-tags-column a[data-tag-name='1girl']").click

      assert_tag_colors("tag-type-0": ["1girl"])
      assert_empty @lookups
    end

    should "leave metatags shown in the related tags uncolored" do
      @user.update!(favorite_tags: "1girl rating:s")
      visit upload_path(@upload)
      assert_selector "#related-tags-container a[data-tag-name='rating:s']"
      paste_tags("rating:s 1girl ")

      assert_tag_colors("tag-type-0": ["1girl"])
    end

    # The tag is under the caret, so it isn't looked up.
    should "color tags already in the box when related tags load asynchronously without looking them up" do
      @user.update!(favorite_tags: "1girl bkub")
      release_related_tags = nil
      stub_browser_request("**/related_tag.js*") { |route| release_related_tags = -> { route.continue } }
      visit upload_path(@upload)
      # Turn off autocomplete, so its results for `bkub` don't color it before the related tags load.
      page.execute_script("$('#post_tag_string').autocomplete('disable')")
      paste_tags("bkub")
      assert_tag_colors

      page.document.synchronize { release_related_tags or raise Capybara::ExpectationNotMet, "related_tag.js wasn't requested" }
      release_related_tags.call
      page.driver.with_playwright_page { |playwright_page| playwright_page.unroute("**/related_tag.js*") }

      assert_tag_colors("tag-type-1": ["bkub"])
      assert_empty @lookups
    end
  end

  # Every tag box is rendered by TagEditorComponent, so checking one page is enough.
  should "not color the tags when the beta feature is disabled" do
    set_beta_feature("colored_tag_input", false)
    fast_signin @user
    visit post_path(create(:post, tag_string: "hatsune_miku", source: ""))
    find("#post-edit-link").click

    assert_field "post_tag_string", with: /hatsune_miku/
    assert_no_selector ".colored-tag-input"
  end

  context "In the post index quick edit form" do
    setup do
      @post1 = create(:post, tag_string: "hatsune_miku", source: "")
      @post2 = create(:post, tag_string: "1girl", source: "")
      fast_signin create(:gold_user, blacklisted_tags: "")
      visit posts_path
      select "Edit", from: "mode"
      @lookups = record_tag_lookups
      within(post_selector(@post1)) { find(".post-preview-link").click }
    end

    should "color the tags of the post being edited" do
      assert_selector "#quick-edit-form #{overlay}"
      assert_tag_colors("tag-type-4": ["hatsune_miku"])
      assert_overlay_matches_textarea # The box has a label above it here.
    end

    should "reset the lookup limit when switching posts while keeping cached tags" do
      paste_tags("#{Array.new(250) { |i| "n_#{i}" }.join(" ")} bkub ")
      page.document.synchronize { @lookups.any? or raise Capybara::ExpectationNotMet, "The tags weren't looked up" }
      assert_tag_colors

      # Switching to post2 resets the lookup limit so `bkub` is looked up, while cached `n_0` is not.
      @lookups.clear
      within(post_selector(@post2)) { find(".post-preview-link").click }
      paste_tags("1girl n_0 bkub ")
      assert_tag_colors("tag-type-0": ["1girl"], "tag-type-1": ["bkub"])
      assert_equal 1, @lookups.size
      assert_no_match(/n_0/, @lookups.first)
    end
  end
end

class ColoredTagInputZoomedSystemTest < ApplicationSystemTestCase
  # Emulate 150% zoom. The other browsers don't give borders fractional widths when emulating it, so they can't show
  # the text wrapping differently.
  run_in :webkit, deviceScaleFactor: 1.5

  should "wrap the text at the same place as the tag box at any width" do
    set_beta_feature("colored_tag_input", true)
    fast_signin create(:user, created_at: 1.month.ago)
    visit post_path(create(:post, tag_string: "goldfish smile", source: ""))
    find("#post-edit-link").click
    assert_selector ".colored-tag-input-overlay", text: "smile"

    # Shrink the tag box until "smile" wraps to the second line, and return the scroll heights at each width.
    heights = page.evaluate_async_script(<<~JS)
      let done = arguments[0];
      let textarea = document.querySelector("#post_tag_string");
      let overlay = document.querySelector(".colored-tag-input-overlay");
      let wrapper = document.querySelector(".colored-tag-input");
      let heights = [];
      wrapper.style.height = "20px";

      (async () => {
        for (let width = 95; width > 75; width -= 0.2) {
          wrapper.style.width = `${width}px`;
          await new Promise(resolve => requestAnimationFrame(() => setTimeout(resolve)));
          heights.push([textarea.scrollHeight, overlay.scrollHeight]);
        }
        done(heights);
      })();
    JS

    assert_operator heights.last.first, :>, heights.first.first
    assert_equal heights.map(&:first), heights.map(&:last)
  end
end
