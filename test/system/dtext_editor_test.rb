require "application_system_test_case"

class DtextEditorSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  # Upload an image from the comment editor's "Insert image" menu.
  def insert_test_image
    find(".new-comment a[title='Insert image']").click
    find(".popup-menu-content input[type=file]", visible: :all).attach_file(Rails.root.join("test/files/jpg/test.jpg").to_s, make_visible: true)
  end

  def click_dtext_button(title)
    selector = ".dtext-editor a[title^='#{title}']"

    all(".dtext-editor-menu .popup-menu-button").last.click unless page.has_selector?(selector, wait: 0)

    find(selector).click
  end

  def select_dtext(start, finish, selector:)
    page.execute_script(<<~JS)
      var el = document.querySelector(#{selector.to_json});
      el.focus();
      el.setSelectionRange(#{start}, #{finish});
    JS
  end

  # Paste text into the field, replacing the selection. The text is copied from a temporary textarea and pasted with real
  # key presses, because Firefox ignores the data in a paste event created by a script.
  def paste_dtext(text, selector:)
    page.execute_script(<<~JS)
      var el = document.querySelector(#{selector.to_json});
      var [start, end] = [el.selectionStart, el.selectionEnd];
      var copy = document.createElement("textarea");
      copy.value = #{text.to_json};
      document.body.append(copy);
      copy.select();
      window.restoreSelection = () => { copy.remove(); el.focus(); el.setSelectionRange(start, end); };
    JS
    send_global_key("Control+c")
    page.execute_script("window.restoreSelection()")
    send_global_key("Control+v")
  end

  context "DText:" do
    should "count Unicode code points in the moderation report reason" do
      comment = create(:comment)
      fast_signin create(:user)
      visit new_moderation_report_path(moderation_report: { model_type: "Comment", model_id: comment.id })

      reason = find_field("Reason")
      assert_selector ".dtext-input-counter-text", text: "0/140"

      reason.native.fill("😀" * 140)
      assert_selector ".dtext-input-counter-text", text: "140/140"
      assert_no_selector ".dtext-input-counter-text.text-error"

      reason.native.fill("😀" * 141)
      assert_selector ".dtext-input-counter-text.text-error", text: "141/140"
    end

    context "the full editor" do
      setup do
        @user = create(:user)
        @post = create(:post)

        fast_signin @user
        visit post_path(@post)
        find(".new-comment .expand-comment-response").click

        @full_editor_selector = ".new-comment textarea.dtext"
        @full_editor_field = find(@full_editor_selector)
      end

      should "open the DText help in a dialog" do
        find(".new-comment .dtext-editor a[href='/static/dtext_help']").click

        assert_selector "dialog .dialog-title", text: "DText Help"
        assert_selector "dialog #dtext-help"
      end

      should "wrap the selected word in the right markup when clicking each toolbar button" do
        # The titles show Cmd instead of Ctrl for some shortcuts on macOS, like in WebKit.
        mod = (mod_key == :meta) ? "⌘" : "Ctrl+"

        {
          "Bold (#{mod}B)" => "hello [b]world[/b]",
          "Italics (#{mod}I)" => "hello [i]world[/i]",
          "Wiki link (#{mod}K)" => "hello [[world]]",
          "Strikethrough (#{mod}S)" => "hello [s]world[/s]",
          "Underline (#{mod}U)" => "hello [u]world[/u]",
          "External link (Ctrl+L)" => 'hello "world":[https://www.example.com]',
          "Search link (Ctrl+{)" => "hello {{world}}",
          "Spoiler (#{mod}/)" => "hello [spoiler]world[/spoiler]",
          "Expand (#{mod}E)" => "hello \n[expand]\nworld\n[/expand]\n",
          "Quote (Ctrl+Q)" => "hello \n[quote]\nworld\n[/quote]\n",
          "Code (Ctrl+M)" => "hello \n[code]\nworld\n[/code]\n",
          "Horizontal rule" => "hello \n[hr]\nworld",
          "No formatting" => "hello \n[nodtext]\nworld\n[/nodtext]\n",
        }.each do |title, expected_markup|
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          click_dtext_button(title)

          assert_equal expected_markup, @full_editor_field.value, "clicking #{title} should wrap the selected word in #{expected_markup.inspect}"
        end
      end

      context "keyboard shortcuts" do
        should "wrap the selected word the same way the toolbar buttons do" do
          mod = mod_key

          {
            [mod, "b"] => "hello [b]world[/b]",
            [mod, "i"] => "hello [i]world[/i]",
            [mod, "k"] => "hello [[world]]",
            [mod, "s"] => "hello [s]world[/s]",
            [mod, "u"] => "hello [u]world[/u]",
            [:control, "l"] => 'hello "world":[https://www.example.com]',
            [mod, "/"] => "hello [spoiler]world[/spoiler]",
            [mod, "e"] => "hello \n[expand]\nworld\n[/expand]\n",
            [:control, "q"] => "hello \n[quote]\nworld\n[/quote]\n",
            [:control, "m"] => "hello \n[code]\nworld\n[/code]\n",
          }.each do |keys, expected_markup|
            @full_editor_field.set("hello world")
            select_dtext(6, 11, selector: @full_editor_selector)

            @full_editor_field.send_keys(keys)

            assert_equal expected_markup, @full_editor_field.value, "#{keys.join("+")} should wrap the selected word in #{expected_markup.inspect}"
          end
        end

        should "remove the markup when a shortcut is pressed again with the cursor in the word" do
          @full_editor_field.set("hello")

          @full_editor_field.send_keys([mod_key, "b"])
          assert_equal "[b]hello[/b]", @full_editor_field.value

          @full_editor_field.send_keys([mod_key, "b"])
          assert_equal "hello", @full_editor_field.value
        end

        should "work on non-Latin keyboard layouts" do
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          # On a Russian keyboard, the B key types "и".
          mod = mod_key
          send_keydown(@full_editor_field, key: "и", code: "KeyB", ctrlKey: mod == :control, metaKey: mod == :meta)

          assert_equal "hello [b]world[/b]", @full_editor_field.value
        end

        should "make a search link with Ctrl+Shift+{" do
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          @full_editor_field.send_keys([:control, :shift, "{"])

          assert_equal "hello {{world}}", @full_editor_field.value
        end

        should "ignore shortcuts while an IME is composing text" do
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          format_event_allowed = send_keydown(@full_editor_field, key: "b", code: "KeyB", ctrlKey: true, isComposing: true)
          preview_event_allowed = send_keydown(@full_editor_field, key: "p", code: "KeyP", ctrlKey: true, key_code: 229)

          assert format_event_allowed
          assert preview_event_allowed
          assert_equal "hello world", @full_editor_field.value
          assert_visible @full_editor_selector
        end

        should 'wrap selected text in quotes when pressing "' do
          @full_editor_field.set("hello world foo")
          select_dtext(6, 11, selector: @full_editor_selector)
          @full_editor_field.send_keys('"')
          assert_equal 'hello "world" foo', @full_editor_field.value

          @full_editor_field.set("hello world")
          select_dtext(5, 5, selector: @full_editor_selector)
          @full_editor_field.send_keys('"')
          assert_equal 'hello" world', @full_editor_field.value

          @full_editor_field.set("hello   world")
          select_dtext(5, 8, selector: @full_editor_selector)
          @full_editor_field.send_keys('"')
          assert_equal 'hello"world', @full_editor_field.value
        end

        should "wrap selected text properly when replying to a comment with CRLF newlines" do
          comment = as(@user) { create(:comment, post: @post, body: "line1\r\nhello comment") }
          visit post_path(@post)

          within "#comment_#{comment.id}" do
            click_link "Reply"
          end

          editor_field = find(@full_editor_selector, visible: :visible)
          assert_includes editor_field.value, "line1\nhello comment"

          start = editor_field.value.rindex("comment")
          select_dtext(start, start + "comment".length, selector: @full_editor_selector)
          editor_field.send_keys('"')

          assert_includes editor_field.value, 'hello "comment"'
        end
      end

      context "on a Mac" do
        setup do
          emulate_mac
          visit post_path(@post)
          find(".new-comment .expand-comment-response").click
          @full_editor_field = find(@full_editor_selector)
        end

        should "use Cmd for the formatting shortcuts" do
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          @full_editor_field.send_keys([:meta, "b"])

          assert_equal "hello [b]world[/b]", @full_editor_field.value
        end

        should "use Ctrl for the shortcuts whose Cmd versions macOS keeps for itself" do
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          @full_editor_field.send_keys([:control, "q"])

          assert_equal "hello \n[quote]\nworld\n[/quote]\n", @full_editor_field.value
        end

        should "leave Ctrl+B to the text field" do
          @full_editor_field.set("hello world")
          select_dtext(6, 11, selector: @full_editor_selector)

          @full_editor_field.send_keys([:control, "b"])

          assert_equal "hello world", @full_editor_field.value
        end

        should "switch to preview mode with Cmd+P" do
          @full_editor_field.set("[[1girl]]")
          @full_editor_field.send_keys([:meta, "p"])

          assert_selector ".new-comment .dtext-preview:focus .dtext-wiki-link", text: "1girl"
        end

        should "show the Mac shortcuts in the toolbar tooltips" do
          assert_selector ".new-comment a[title='Bold (⌘B)']"
        end
      end

      should "focus the emoji search box when the emoji menu is opened" do
        find(".new-comment a[title='Insert emoji']").click

        assert_selector ".emoji-search:focus"
      end

      should "focus the image URL box when the image menu is opened" do
        find(".new-comment a[title='Insert image']").click

        assert_selector "input[placeholder='Paste image URL']:focus"
      end

      should "close the emoji menu when Escape is pressed in the emoji search box" do
        find(".new-comment a[title='Insert emoji']").click
        find(".emoji-search:focus").send_keys(:escape)

        assert_no_selector ".emoji-search", visible: :visible
      end

      should "filter the emoji menu by the search term, and insert the clicked emoji" do
        stub_const(DText, :DEFAULT_EMOJI_MAP, { "smile" => "😄", "Smirk" => "😏", "heart" => "❤️" }) do
          visit post_path(@post)
          find(".new-comment .expand-comment-response").click
          find(@full_editor_selector).set("hello ")

          find(".new-comment a[title='Insert emoji']").click
          find(".emoji-search:focus").set(":sm")

          assert_selector ".popup-menu-content emoji[title=':smile:']", visible: :visible
          assert_selector ".popup-menu-content emoji[title=':Smirk:']", visible: :visible
          assert_no_selector ".popup-menu-content emoji[title=':heart:']", visible: :visible

          find(".popup-menu-content emoji[title=':Smirk:']").click

          assert_no_selector ".emoji-search", visible: :visible
          assert_equal "hello :Smirk:", find(@full_editor_selector).value
        end
      end

      should "insert an uploaded image from the image menu" do
        insert_test_image

        assert_field @full_editor_field[:id], with: /\A\* !asset #\d+\z/
        assert_no_selector ".popup-menu-content", visible: :visible
      end

      should "show an error when uploading an image returns an error without a message" do
        stub_browser_request("**/uploads.json", status: 500, json: { success: false, message: "" })
        insert_test_image

        assert_notice "Upload failed. Try again."
      end

      should "show an error when uploading an image returns an HTML error page" do
        stub_browser_request("**/uploads.json", status: 502, contentType: "text/html", body: "<h1>Bad Gateway</h1>")
        insert_test_image

        assert_notice "Upload failed. Try again."
      end

      should "show an error when the server can't be reached while uploading an image" do
        stub_browser_request("**/uploads.json", &:abort)
        insert_test_image

        assert_notice "Upload failed. Try again."
      end

      should "insert the good images and show an error for the rest when some of them are corrupt" do
        files = %w[test-corrupt.jpg test.jpg].map { |name| Rails.root.join("test/files/jpg", name).to_s }
        find(".new-comment a[title='Insert image']").click
        find(".popup-menu-content input[type=file]", visible: :all).attach_file(files, make_visible: true)

        assert_field @full_editor_field[:id], with: /\A\* !asset #\d+\z/
        assert_notice "1 of 2 files couldn't be uploaded: File is corrupt"
      end

      context "when checking the status of an uploaded image fails" do
        setup do
          # WebKit doesn't give Playwright the uploaded file, so `route.fetch` would send the upload without it.
          skip "WebKit can't resend file uploads with route.fetch" if browser_name == "Webkit"

          page.execute_script("Danbooru.Utility.upload_poll_delay = 10")
          # Make the upload look unfinished when it's created, so the page has to check its status.
          stub_browser_request("**/uploads.json") do |route|
            response = route.fetch
            route.fulfill(response: response, json: response.json.merge("status" => "pending"))
          end
        end

        should "insert the image if a later check succeeds" do
          stub_browser_request("**/uploads/*.json", times: 1, &:abort)

          insert_test_image

          assert_field @full_editor_field[:id], with: /\A\* !asset #\d+\z/
        end

        should "show an error after several failures in a row" do
          stub_browser_request("**/uploads/*.json", &:abort)

          insert_test_image

          assert_notice(/Couldn't check if the upload finished\. Go to upload #\d+ to see it\./)
        end
      end

      context "the edit/preview toggle" do
        should "switch between the editor and the preview" do
          @full_editor_field.set("[[1girl]]")

          find(".new-comment a[title^='Preview']").click

          assert_hidden @full_editor_selector
          assert_selector ".new-comment .dtext-preview .dtext-wiki-link", text: "1girl"

          find(".new-comment a", text: "Edit").click

          assert_visible @full_editor_selector
          assert_equal "[[1girl]]", @full_editor_field.value
        end

        should "switch modes with Ctrl+P, and focus the preview in preview mode and the input in edit mode" do
          @full_editor_field.set("[[1girl]]")
          @full_editor_field.send_keys([mod_key, "p"])

          assert_selector ".new-comment .dtext-preview:focus .dtext-wiki-link", text: "1girl"

          send_global_key("#{mod_key.capitalize}+p")

          assert_selector "#{@full_editor_selector}:focus"
          assert_equal "[[1girl]]", @full_editor_field.value
        end
      end

      context "Ctrl+P outside the editor" do
        should "not switch the editor to preview mode" do
          @full_editor_field.set("[[1girl]]")
          page.execute_script("document.activeElement.blur()")

          send_global_key("#{mod_key.capitalize}+p")

          assert_visible @full_editor_selector
        end
      end

      context "when the preview request times out" do
        should "show an error notice and revert to edit mode" do
          page.execute_script(<<~JS)
            $.ajax = function() {
              return $.Deferred().reject({ statusText: "timeout" }, "timeout").promise();
            };
          JS

          @full_editor_field.set("[[1girl]]")
          find(".new-comment a[title^='Preview']").click

          assert_notice "Failed to load preview"
          assert_visible @full_editor_selector
          assert_equal "[[1girl]]", @full_editor_field.value
        end
      end

      should "keep showing the new preview when an outdated preview request finishes last" do
        previews = Thread::Queue.new
        stub_browser_request("**/dtext_preview") { |route| previews << route }

        @full_editor_field.set("old text")
        find(".new-comment a[title^='Preview']").click
        old_preview = previews.pop(timeout: 5)

        # The preview is focused a moment after the request is sent.
        assert_selector ".new-comment .dtext-preview:focus"
        send_global_key("#{mod_key.capitalize}+p")
        assert_selector "#{@full_editor_selector}:focus"

        @full_editor_field.set("new text")
        send_global_key("#{mod_key.capitalize}+p")
        previews.pop(timeout: 5).continue
        assert_selector ".new-comment .dtext-preview", text: "new text"

        old_preview.fulfill(contentType: "text/html", body: "<p>old text</p>")
        page.driver.with_playwright_page { |playwright_page| playwright_page.wait_for_function("() => jQuery.active === 0") }

        assert_selector ".new-comment .dtext-preview", text: "new text"
      end

      should "keep showing the new preview when the text changes while the preview is loading" do
        previews = Thread::Queue.new
        stub_browser_request("**/dtext_preview") { |route| previews << route }

        @full_editor_field.set("old text")
        find(".new-comment a[title^='Preview']").click
        old_preview = previews.pop(timeout: 5)

        # Change the text the same way quoting a comment does.
        page.execute_script("document.querySelector('.new-comment .dtext-editor').editor.dtext = 'new text'")
        previews.pop(timeout: 5).continue
        assert_selector ".new-comment .dtext-preview", text: "new text"

        old_preview.fulfill(contentType: "text/html", body: "<p>old text</p>")
        page.driver.with_playwright_page { |playwright_page| playwright_page.wait_for_function("() => jQuery.active === 0") }

        assert_selector ".new-comment .dtext-preview", text: "new text"
      end

      context "pasting a URL" do
        should "convert a same-site URL to a shortlink" do
          url = URI.join(current_url, "/posts/123").to_s
          @full_editor_field.set("hello ")
          select_dtext(6, 6, selector: @full_editor_selector)

          paste_dtext(url, selector: @full_editor_selector)

          assert_equal "hello post #123", @full_editor_field.value
        end

        should "convert a wiki page URL with a dot in the title to a wiki link" do
          url = URI.join(current_url, "/wiki_pages/st._louis_(azur_lane)").to_s
          @full_editor_field.set("hello ")
          select_dtext(6, 6, selector: @full_editor_selector)

          paste_dtext(url, selector: @full_editor_selector)

          assert_equal "hello [[st. louis (azur lane)]]", @full_editor_field.value
        end

        should "convert a wiki page URL with a # in the title to a working wiki link" do
          paste_dtext(URI.join(current_url, "/wiki_pages/foo_%23bar").to_s, selector: @full_editor_selector)
          assert_equal "[[foo #bar]]", @full_editor_field.value

          click_dtext_button("Preview")
          assert_selector ".new-comment .dtext-preview a[href='/wiki_pages/foo_%23bar']", text: "foo #bar"
        end

        should "not convert a wiki page API URL to a wiki link" do
          url = URI.join(current_url, "/wiki_pages/touhou.json").to_s
          @full_editor_field.set("hello ")
          select_dtext(6, 6, selector: @full_editor_selector)

          paste_dtext(url, selector: @full_editor_selector)

          assert_equal "hello #{url}", @full_editor_field.value
        end

        should "not convert the show_or_new and new wiki page URLs to wiki links" do
          show_or_new_url = URI.join(current_url, "/wiki_pages/show_or_new?title=touhou").to_s
          @full_editor_field.set("hello ")
          select_dtext(6, 6, selector: @full_editor_selector)
          paste_dtext(show_or_new_url, selector: @full_editor_selector)
          assert_equal "hello #{show_or_new_url}", @full_editor_field.value

          new_url = "#{URI.join(current_url, "/wiki_pages/new")}?wiki_page[title]=touhou"
          @full_editor_field.set("hello ")
          select_dtext(6, 6, selector: @full_editor_selector)
          paste_dtext(new_url, selector: @full_editor_selector)
          assert_equal "hello #{new_url}", @full_editor_field.value
        end

        should "convert a URL to a page or post in a forum topic to a shortlink" do
          url = URI.join(current_url, "/forum_topics/1234?page=2").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "topic #1234/p2", @full_editor_field.value

          url = URI.join(current_url, "/forum_topics/1234#forum_post_5678").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "forum #5678", @full_editor_field.value

          url = URI.join(current_url, "/forum_topics/1234?page=2#forum_post_5678").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "forum #5678", @full_editor_field.value

          url = URI.join(current_url, "/forum_topics/1234?page=b5678").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value
        end

        should "not convert a URL to a page or section of a post, pool, or wiki page" do
          url = URI.join(current_url, "/pools/1234?page=2").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value

          url = URI.join(current_url, "/posts/1234#comment_5678").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value

          url = URI.join(current_url, "/wiki_pages/touhou#dtext-see-also").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value
        end

        should "convert a URL to a wiki with a question mark in its title to a wiki link" do
          url = URI.join(current_url, "/wiki_pages/who_is_she%3F").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "[[who is she?]]", @full_editor_field.value
        end

        should "convert a URL with a query string that isn't a page number to a shortlink" do
          url = URI.join(current_url, "/posts/1234?q=touhou").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "post #1234", @full_editor_field.value

          url = URI.join(current_url, "/wiki_pages/touhou?z=1").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "[[touhou]]", @full_editor_field.value
        end

        should "convert a URL to a wiki ID to a wiki ID link" do
          url = URI.join(current_url, "/wiki_pages/10933").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "wiki #10933", @full_editor_field.value
        end

        should "not convert a URL to a wiki with a pipe in its title to a wiki link" do
          url = URI.join(current_url, "/wiki_pages/8%7C").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value
        end

        should "not convert the edit page of a wiki to a wiki link" do
          url = URI.join(current_url, "/wiki_pages/touhou/edit").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value

          url = URI.join(current_url, "/wiki_pages/fate/stay_night/edit").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal url, @full_editor_field.value

          url = URI.join(current_url, "/wiki_pages/fate/stay_night").to_s
          @full_editor_field.set("")
          paste_dtext(url, selector: @full_editor_selector)
          assert_equal "[[fate/stay night]]", @full_editor_field.value
        end

        should "convert a URL from an alternate domain to a shortlink" do
          Danbooru.config.stubs(:alternate_domains).returns(["betabooru.donmai.us", "safebooru.donmai.us"])
          visit post_path(@post)
          find(".new-comment .expand-comment-response").click
          @full_editor_field = find(@full_editor_selector)

          @full_editor_field.set("hello ")
          select_dtext(6, 6, selector: @full_editor_selector)
          paste_dtext("https://safebooru.donmai.us/posts/123", selector: @full_editor_selector)

          assert_equal "hello post #123", @full_editor_field.value
        end

        should "create a named link when text is selected" do
          same_site_url = URI.join(current_url, "/posts/123").to_s
          {
            "https://example.com" => 'hello "world":[https://example.com]',
            "https://example.com/posts?search[id]=1" => 'hello "world":[https://example.com/posts?search%5Bid%5D=1]',
            same_site_url => %{hello "world":[#{same_site_url}]},
          }.each do |url, expected|
            @full_editor_field.set("hello world")
            select_dtext(6, 11, selector: @full_editor_selector)
            paste_dtext(url, selector: @full_editor_selector)
            assert_equal expected, @full_editor_field.value
          end
        end

        should "overwrite the selection when pasting over a URL, whitespace, or non-URL text" do
          @full_editor_field.set("hello https://old.example.com")
          select_dtext(6, 29, selector: @full_editor_selector)
          paste_dtext("https://new.example.com", selector: @full_editor_selector)
          assert_equal "hello https://new.example.com", @full_editor_field.value

          @full_editor_field.set("hello   world")
          select_dtext(5, 8, selector: @full_editor_selector)
          paste_dtext("https://example.com", selector: @full_editor_selector)
          assert_equal "hellohttps://example.comworld", @full_editor_field.value

          ["rating:s", "javascript:alert(1)", "https://example.com extra"].each do |text|
            @full_editor_field.set("hello world")
            select_dtext(6, 11, selector: @full_editor_selector)
            paste_dtext(text, selector: @full_editor_selector)
            assert_equal "hello #{text}", @full_editor_field.value
          end
        end

        should "escape quotes in the selected text when creating a named link" do
          @full_editor_field.set('hello  say "hi" ')
          select_dtext(6, 16, selector: @full_editor_selector)
          paste_dtext("https://example.com", selector: @full_editor_selector)

          assert_equal 'hello  "say &quot;hi&quot;":[https://example.com] ', @full_editor_field.value
          assert_equal "say &quot;hi&quot;", page.evaluate_script("(el => el.value.substring(el.selectionStart, el.selectionEnd))(document.querySelector(#{@full_editor_selector.to_json}))")
        end

        should "overwrite the selection when it contains newlines" do
          @full_editor_field.set("hello\nworld")
          select_dtext(0, 11, selector: @full_editor_selector)
          paste_dtext("https://example.com", selector: @full_editor_selector)
          assert_equal "https://example.com", @full_editor_field.value
        end
      end

      context "the length counter" do
        should "update as text is typed, and turn red past the max length" do
          @full_editor_field.native.fill("x" * 5000)
          assert_hidden ".new-comment .dtext-input-counter-text"

          @full_editor_field.native.fill("x" * 12_001)
          assert_visible ".new-comment .dtext-input-counter-text", text: "12001/15000"
          assert_no_selector ".new-comment .dtext-input-counter-text.text-error"

          @full_editor_field.native.fill("x" * 15_001)
          assert_selector ".new-comment .dtext-input-counter-text.text-error", text: "15001/15000"
        end
      end
    end

    context "the inline editor" do
      setup do
        @moderator = create(:moderator_user)

        fast_signin @moderator, reauthenticate: true
        visit new_ban_path
      end

      should "update the counter as text is typed, and turn red past the max length" do
        assert_selector ".dtext-input-counter-text", text: "0/600"
        assert_no_selector ".dtext-input-counter-text.text-error"

        find_field("Reason").native.fill("x" * 500)
        assert_selector ".dtext-input-counter-text", text: "500/600"
        assert_no_selector ".dtext-input-counter-text.text-error"

        find_field("Reason").native.fill("x" * 601)
        assert_selector ".dtext-input-counter-text.text-error", text: "601/600"
      end

      should "toggle between edit and preview mode" do
        find_field("Reason").set("[[1girl]]")

        find("a[title^='Preview']").click

        assert_hidden "input#ban_reason"
        assert_selector ".dtext-preview .dtext-wiki-link", text: "1girl"

        find("a[title^='Edit']").click

        assert_visible "input#ban_reason"
        assert_equal "[[1girl]]", find_field("Reason").value
      end

      should "not show the previous preview while a new one is loading" do
        find_field("Reason").set("old text")
        find("a[title^='Preview']").click
        assert_selector ".dtext-preview", text: "old text"
        find("a[title^='Edit']").click

        previews = Thread::Queue.new
        stub_browser_request("**/dtext_preview") { |route| previews << route }

        find_field("Reason").set("new text")
        find("a[title^='Preview']").click
        new_preview = previews.pop(timeout: 5)
        assert_no_selector ".dtext-preview", text: "old text", wait: 1

        new_preview.continue
        assert_selector ".dtext-preview", text: "new text"
      end

      should "focus the preview in preview mode, and the input in edit mode" do
        find("a[title^='Preview']").click
        assert_selector ".dtext-preview:focus"

        find("a[title^='Edit']").click
        assert_selector "input#ban_reason:focus"
      end

      should "vertically center the preview toggle icon in the input" do
        input_box = find("input#ban_reason").native.bounding_box
        icon_box = find("a[title^='Preview'] svg").native.bounding_box

        assert_in_delta input_box["y"] + (input_box["height"] / 2), icon_box["y"] + (icon_box["height"] / 2), 0.5
      end

      should "not show long previews under the toggle icon" do
        find_field("Reason").set("[[1girl]] #{"word " * 100}")
        find("a[title^='Preview']").click
        assert_selector ".dtext-preview .dtext-wiki-link"

        text_right = find(".dtext-preview-content").native.bounding_box.then { it["x"] + it["width"] }
        icon_left = find("a[title^='Edit'] svg").native.bounding_box["x"]

        assert_operator text_right, :<=, icon_left
      end

      should "keep the scroll position of long text when previewing" do
        find_field("Reason").send_keys("[[1girl]] #{"word " * 40}end")
        assert_operator page.evaluate_script("document.querySelector('#ban_reason').scrollLeft"), :>, 0

        find("a[title^='Preview']").click
        assert_selector ".dtext-preview .dtext-wiki-link"

        scroll_left, max_scroll = page.evaluate_script("(el => [el.scrollLeft, el.scrollWidth - el.clientWidth])(document.querySelector('.dtext-preview-content'))")
        assert_in_delta max_scroll, scroll_left, 2, "the preview should be scrolled to the end, like the input"
      end

      should "keep the same size when previewing an empty field" do
        input_height = find("input#ban_reason").native.bounding_box["height"]

        find("a[title^='Preview']").click
        assert_selector ".dtext-preview", visible: :visible

        assert_in_delta input_height, find(".dtext-preview").native.bounding_box["height"], 1
      end

      should "toggle preview mode with Ctrl+P" do
        find_field("Reason").set("[[1girl]]")
        find_field("Reason").send_keys([mod_key, "p"])

        assert_selector ".dtext-preview .dtext-wiki-link", text: "1girl"

        send_global_key("#{mod_key.capitalize}+p")

        assert_visible "input#ban_reason"
        assert_equal "[[1girl]]", find_field("Reason").value
      end

      should 'create links on URL paste and wrap selected text when pressing "' do
        find_field("Reason").set("hello world")
        select_dtext(6, 11, selector: "input#ban_reason")
        paste_dtext("https://example.com", selector: "input#ban_reason")
        assert_equal 'hello "world":[https://example.com]', find_field("Reason").value

        find_field("Reason").set("hello world")
        select_dtext(6, 11, selector: "input#ban_reason")
        find_field("Reason").send_keys('"')
        assert_equal 'hello "world"', find_field("Reason").value
      end

      should "convert a same-site URL to a shortlink on paste" do
        find_field("Reason").set("hello ")
        select_dtext(6, 6, selector: "input#ban_reason")
        paste_dtext(URI.join(current_url, "/posts/123").to_s, selector: "input#ban_reason")

        assert_equal "hello post #123", find_field("Reason").value
      end

      should "apply inline formatting shortcuts" do
        find_field("Reason").set("hello world")
        select_dtext(6, 11, selector: "input#ban_reason")
        find_field("Reason").send_keys([mod_key, "b"])
        assert_equal "hello [b]world[/b]", find_field("Reason").value
      end

      should "not apply block formatting shortcuts" do
        [[:control, "q"], [mod_key, "e"], [:control, "m"]].each do |keys|
          find_field("Reason").set("hello world")
          select_dtext(6, 11, selector: "input#ban_reason")
          find_field("Reason").send_keys(keys)
          assert_equal "hello world", find_field("Reason").value, "#{keys.join("+")} shouldn't insert block tags"
        end
      end
    end
  end
end

class DtextEditorFirefoxSystemTest < ApplicationSystemTestCase
  run_in :firefox

  context "The inline DText editor" do
    should "not cut off the bottom of the text in previews" do
      fast_signin create(:moderator_user), reauthenticate: true
      visit new_ban_path
      find_field("Reason").set("asd [[1girl]]")
      find("a[title^='Preview']").click

      link_bottom = find(".dtext-preview .dtext-wiki-link").native.bounding_box.then { it["y"] + it["height"] }
      content_bottom = find(".dtext-preview-content").native.bounding_box.then { it["y"] + it["height"] }

      assert_operator link_bottom, :<=, content_bottom
    end

    # Firefox doesn't let inputs have a line height below `normal`, so the preview has to copy it.
    should "use the same line height in the preview as in the input" do
      fast_signin create(:moderator_user), reauthenticate: true
      visit new_ban_path
      find_field("Reason").set("asd test")
      input_line_height = page.evaluate_script("getComputedStyle(document.querySelector('#ban_reason')).lineHeight")

      find("a[title^='Preview']").click
      assert_selector ".dtext-preview-content", text: "asd test"

      assert_equal input_line_height, page.evaluate_script("getComputedStyle(document.querySelector('.dtext-preview-content')).lineHeight")
    end
  end
end
