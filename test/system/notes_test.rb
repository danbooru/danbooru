require "application_system_test_case"

class NotesSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  # Draw a note box by dragging on the image, starting at (x, y) and dragging by (width, height) pixels.
  def draw_note(x:, y:, width:, height:)
    image_box = find("#image").with_playwright_element_handle(&:bounding_box)

    page.driver.with_playwright_page do |playwright_page|
      playwright_page.mouse.move(image_box["x"] + x, image_box["y"] + y)
      playwright_page.mouse.down
      playwright_page.mouse.move(image_box["x"] + x + width, image_box["y"] + y + height, steps: 5)
      playwright_page.mouse.up
    end
  end

  # Drag the element matching the CSS selector by (dx, dy) pixels with the mouse, starting from its center.
  def mouse_drag(selector, dx:, dy:)
    box = find(selector).with_playwright_element_handle(&:bounding_box)
    x = box["x"] + (box["width"] / 2)
    y = box["y"] + (box["height"] / 2)

    page.driver.with_playwright_page do |playwright_page|
      playwright_page.mouse.move(x, y)
      playwright_page.mouse.down
      playwright_page.mouse.move(x + dx, y + dy, steps: 5)
      playwright_page.mouse.up
    end
  end

  # The note's [x, y, width, height] in image pixels, and the scale of the image on the screen.
  def note_position #: [Integer, Integer, Integer, Integer, Float]
    page.evaluate_script(<<~JS)
      (() => {
        const note = Array.from(Danbooru.Note.notes)[0];
        return [note.x, note.y, note.w, note.h, note.scale_factor];
      })()
    JS
  end

  # Hover over the note box to reveal its body, then click the body to open the edit dialog.
  def open_note_edit_dialog
    find(".note-box").hover
    find(".note-body").click
  end

  # Click the bottom left corner of the image, where it isn't covered by the note or the edit dialog.
  def hide_notes
    box = find("#image").with_playwright_element_handle(&:bounding_box)
    page.driver.with_playwright_page { |playwright_page| playwright_page.mouse.click(box["x"] + 8, box["y"] + box["height"] - 8) }
    assert_selector ".note-container.hide-notes"
  end

  context "Notes:" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      # Use a real image. WebKit shrinks broken images to a thin strip, which leaves no room to draw or move notes.
      @post = create(:post_with_file, tag_string: "tagme")
      fast_signin @user
    end

    should "keep the translation mode notice when preloading the note edit dialog fails" do
      stub_browser_request("**/notes/new*", times: 1, status: 500, contentType: "text/javascript", body: 'Danbooru.Notice.error("Server error");')
      visit post_path(@post)
      click_link "Add note"
      draw_note(x: 50, y: 50, width: 100, height: 80)
      open_note_edit_dialog

      assert_selector "dialog.note-edit-dialog .dialog-title", text: "Creating new note"
      assert_notice(/\ATranslation mode is on\./)
    end

    context "creating a note" do
      setup do
        visit post_path(@post)
        click_link "Add note"
        draw_note(x: 50, y: 50, width: 100, height: 80)
        open_note_edit_dialog
      end

      should "show the note edit dialog" do
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Creating new note"
        assert_no_selector "dialog.note-edit-dialog a", text: "History"
      end

      should "preview the note" do
        textarea = find(".note-edit-dialog textarea")
        textarea.hover
        assert_no_selector ".note-body", visible: true

        textarea.set("Preview text")
        within(".note-edit-dialog") { click_button "Preview" }

        assert_selector ".note-body", text: "Preview text"
        assert_equal 0, @post.notes.count
      end

      should "save the note" do
        find(".note-edit-dialog textarea").set("This is a note")
        within(".note-edit-dialog") { click_button "Save" }

        assert_no_selector ".note-edit-dialog"
        assert_no_selector ".note-box.unsaved"
        assert_equal 1, @post.notes.count
        assert_equal "This is a note", @post.notes.last.body
      end

      should "only create one note when Save is double clicked" do
        find(".note-edit-dialog textarea").set("This is a note")
        within(".note-edit-dialog") { find("button", text: "Save").double_click }

        assert_no_selector ".note-edit-dialog"
        assert_no_selector ".note-box.unsaved"
        assert_equal 1, @post.notes.count
      end

      should "save the note with Cmd+Return" do
        find(".note-edit-dialog textarea").set("This is a note")
        find(".note-edit-dialog textarea").send_keys([:meta, :enter])

        assert_no_selector ".note-edit-dialog"
        assert_equal "This is a note", @post.notes.last&.body
      end

      should "save the note with Ctrl+Return" do
        find(".note-edit-dialog textarea").set("This is a note")
        find(".note-edit-dialog textarea").send_keys([:control, :enter])

        assert_no_selector ".note-edit-dialog"
        assert_equal "This is a note", @post.notes.last&.body
      end

      should "show an error if the post has too many notes" do
        stub_const(Note, :MAX_NOTES_PER_POST, 0) do
          find(".note-edit-dialog textarea").set("This is a note")
          within(".note-edit-dialog") { click_button "Save" }

          assert_notice(/Post can't have more than 0 notes/)
          assert_selector ".note-edit-dialog"
          assert_selector ".note-box.unsaved"
          assert_selector ".note-edit-dialog button:not([disabled])", text: "Save"
          assert_equal 0, @post.notes.count
        end
      end

      should "show an error and let the note be saved again if the request fails" do
        find(".note-edit-dialog textarea").set("This is a note")

        stub_browser_request("**/notes.json", times: 1, &:abort)
        within(".note-edit-dialog") { click_button "Save" }
        assert_notice(/Couldn't save the note/)

        within(".note-edit-dialog") { click_button "Save" }

        assert_no_selector ".note-edit-dialog"
        assert_equal 1, @post.notes.count
      end
    end

    context "moving and resizing a note" do
      should "nudge and resize the selected note with the arrow keys" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "note") }
        visit post_path(@post)
        find(".note-box").click
        assert_selector ".note-box.movable"
        note_box = "Array.from(Danbooru.Note.notes).map(note => [note.x, note.y, note.w, note.h])[0]"

        send_global_key("ArrowRight")
        send_global_key("ArrowDown")
        assert_equal [51, 51, 100, 80], page.evaluate_script(note_box)

        send_global_key("ArrowLeft")
        send_global_key("ArrowUp")
        assert_equal [50, 50, 100, 80], page.evaluate_script(note_box)

        send_global_key("Shift+ArrowRight")
        send_global_key("Shift+ArrowDown")
        assert_equal [50, 50, 101, 81], page.evaluate_script(note_box)

        send_global_key("Shift+ArrowLeft")
        send_global_key("Shift+ArrowUp")
        assert_equal [50, 50, 100, 80], page.evaluate_script(note_box)
      end

      should "move the caret instead of the note when an arrow key is pressed in the edit dialog" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "Existing note") }
        visit post_path(@post)
        find(".note-box").click
        assert_selector ".note-box.movable"
        find(".note-body").click
        textarea = find(".note-edit-dialog textarea")
        textarea.click
        textarea.evaluate_script("this.setSelectionRange(5, 5)")

        send_global_key("ArrowRight")
        send_global_key("Shift+ArrowRight")

        assert_equal [6, 7], textarea.evaluate_script("[this.selectionStart, this.selectionEnd]")
        assert_equal [50, 50, 100, 80], note_position.take(4)
      end
    end

    context "a note containing a link" do
      setup do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: '<a href="#plain">plain link</a> <a href="#bold"><b>bold link</b></a>') }
        visit post_path(@post)
        find(".note-box").hover
      end

      should "follow the link instead of opening the edit dialog when the link is clicked" do
        find(".note-body a", text: "plain link").click

        assert page.current_url.end_with?("#plain")
        assert_no_selector ".note-edit-dialog"
      end

      should "follow the link instead of opening the edit dialog when formatted text inside the link is clicked" do
        find(".note-body a b", text: "bold link").click

        assert page.current_url.end_with?("#bold")
        assert_no_selector ".note-edit-dialog"
      end
    end

    context "a note containing <tn> tags and newlines" do
      setup do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: %{<b title="a <tn> b">line one</b>\nline two<tn>translator note</tn>}) }
        visit post_path(@post)
        find(".note-box").hover
      end

      should "show <tn> tags as paragraphs" do
        assert_selector ".note-body > tn", text: "translator note"
        find(".note-body > tn").assert_matches_style(display: "block")
      end

      should "render newlines as line breaks" do
        assert_selector ".note-body > br", visible: :all, count: 1
        assert_selector ".note-body", text: "line one\nline two"
      end

      should "leave <tn> inside attributes alone" do
        assert_selector %{.note-body > b[title="a <tn> b"]}, text: "line one"
      end

      should "leave newlines inside attributes alone" do
        as(@user) { create(:note, post: @post, body: "<b title=\"foo\nbar\">text</b>") }
        visit post_path(@post)

        assert_equal("foo\nbar", find(".note-body > b[title^=foo]", visible: :all)[:title])
      end

      should "not turn text inside attributes into elements" do
        html = %{<b title="<tn><i class=inner>">text</i></b>}
        evaluate_script("Array.from(Danbooru.Note.notes)[0].body.display_text(#{html.to_json})")

        assert_selector %{.note-body > b[title="<tn><i class=inner>"]}, text: "text"
        assert_no_selector ".note-body .inner", visible: :all
        assert_no_selector ".note-body tn", visible: :all
      end
    end

    context "a note with nested <tn> tags" do
      should "show both <tn> tags as paragraphs" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "text<tn>outer note<tn>inner note</tn></tn>") }
        visit post_path(@post)
        find(".note-box").hover

        assert_selector ".note-body > tn", text: "outer note"
        assert_selector ".note-body > tn > tn", text: "inner note"
        find(".note-body > tn > tn").assert_matches_style(display: "block")
      end
    end

    context "a note with a <tn> tag inside a <p> tag" do
      should "show the <tn> tag as a paragraph inside the <p> tag" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "<p>text<tn>translator note</tn></p>") }
        visit post_path(@post)
        find(".note-box").hover

        assert_selector ".note-body > p > tn", text: "translator note"
        find(".note-body > p > tn").assert_matches_style(display: "block")
      end
    end

    context "a note with a <tn> tag with a style attribute" do
      should "show the <tn> tag as a paragraph with the style applied" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: %{text<tn style="color: rgb(255, 0, 0)">translator note</tn>}) }
        visit post_path(@post)
        find(".note-box").hover

        assert_selector ".note-body > tn", text: "translator note"
        find(".note-body > tn").assert_matches_style(display: "block", color: "rgb(255, 0, 0)")
      end
    end

    context "an embedded note containing <tn> tags and newlines" do
      setup do
        @post = create(:post, has_embedded_notes: true)
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: %{<b title="a <tn> b">line one</b>\nline two<tn>translator note</tn>}) }
        visit post_path(@post)
      end

      should "show <tn> tags as paragraphs" do
        assert_selector ".note-box.embedded .note-box-inner-border > tn", text: "translator note"
        find(".note-box-inner-border > tn").assert_matches_style(display: "block")
      end

      should "render newlines as line breaks" do
        assert_selector ".note-box-inner-border > br", visible: :all, count: 1
      end

      should "leave <tn> inside attributes alone" do
        assert_selector %{.note-box-inner-border > b[title="a <tn> b"]}, text: "line one"
      end
    end

    context "an embedded note positioned outside the image" do
      setup do
        @post = create(:post, has_embedded_notes: true)
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: %{<div class="fixed inset-0 z-9999">cover</div>}) }
        visit post_path(@post)
      end

      should "be kept inside the image" do
        assert_selector ".note-box.embedded", text: "cover"

        # The point just above the image should be outside the note, not covered by it.
        covered = evaluate_script(<<~JS)
          (() => {
            const image = document.querySelector("#image").getBoundingClientRect();
            const element = document.elementFromPoint(image.left + 10, image.top - 5);
            return element.closest(".note-box") !== null;
          })()
        JS

        assert_equal(false, covered)
      end
    end

    context "an embedded note with a note-box-attributes element without a style" do
      should "be shown along with the other notes" do
        as(@user) do
          @post.update!(has_embedded_notes: true)
          create(:note, post: @post, x: 10, y: 10, width: 100, height: 50, body: '<div class="note-box-attributes level-1">First</div>')
          create(:note, post: @post, x: 200, y: 200, width: 100, height: 50, body: "Second")
        end
        visit post_path(@post)

        assert_selector ".note-box.level-1", text: "First"
        assert_selector ".note-box", text: "Second"
      end
    end

    context "the edit note page" do
      should "not cover the image with the note's outline" do
        note = as(@user) { create(:note, post: @post, x: 0, y: 0, width: @post.image_width, height: @post.image_height) }
        visit edit_note_path(note)
        assert_selector ".image-container.blacklist-initialized img"

        tag_name = page.evaluate_script(<<~JS)
          (() => {
            const box = document.querySelector(".image-container img").getBoundingClientRect();
            return document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2).tagName;
          })()
        JS
        assert_equal("IMG", tag_name)
      end
    end

    context "an existing note" do
      setup do
        @note = as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "Existing note") }
        visit post_path(@post)
        open_note_edit_dialog
      end

      should "show the note edit dialog" do
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{@note.id}"
        assert_selector "dialog.note-edit-dialog a[href='#{note_versions_path(search: { note_id: @note.id })}']", text: "History"
      end

      should "switch to another note when there are no unsaved changes" do
        other_note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Second note") }
        visit post_path(@post)

        all(".note-box")[0].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{@note.id}"

        all(".note-box")[1].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"
        assert_equal "Second note", find("dialog.note-edit-dialog textarea").value

        find("dialog.note-edit-dialog textarea").set("Updated second note")
        within("dialog.note-edit-dialog") { click_button "Save" }

        assert_no_selector "dialog.note-edit-dialog"
        assert_equal "Existing note", @note.reload.body
        assert_equal "Updated second note", other_note.reload.body
      end

      should "confirm before discarding unsaved changes when switching to another note" do
        other_note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Second note") }
        visit post_path(@post)

        all(".note-box")[0].hover
        find(".note-body").click
        find("dialog.note-edit-dialog textarea").set("Unsaved edit")

        all(".note-box")[1].hover
        dismiss_confirm("Discard unsaved changes to this note?") do
          find(".note-body").click
        end

        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{@note.id}"
        assert_equal "Unsaved edit", find("dialog.note-edit-dialog textarea").value

        all(".note-box")[1].hover
        accept_confirm("Discard unsaved changes to this note?") do
          find(".note-body").click
        end

        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"
        assert_equal "Second note", find("dialog.note-edit-dialog textarea").value
      end

      should "switch from a note with several lines without a confirmation when nothing was changed" do
        as(@user) { @note.update!(body: "one\ntwo") }
        other_note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Second note") }
        visit post_path(@post)

        all(".note-box")[0].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{@note.id}"

        all(".note-box")[1].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"
      end

      should "keep the text of a note that couldn't be saved after switching to another note and back" do
        other_note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Second note") }
        visit post_path(@post)

        all(".note-box")[0].hover
        find(".note-body").click
        find("dialog.note-edit-dialog textarea").set("<b>unclosed")
        within("dialog.note-edit-dialog") { click_button "Save" }
        assert_notice(/unclosed or mismatched HTML tags/)
        assert_selector "dialog.note-edit-dialog button:not([disabled])", text: "Save"

        all(".note-box")[1].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"

        all(".note-box")[0].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{@note.id}"
        assert_equal "<b>unclosed", find("dialog.note-edit-dialog textarea").value
      end

      should "edit another note after canceling" do
        other_note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Second note") }
        visit post_path(@post)

        all(".note-box")[0].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{@note.id}"
        within("dialog.note-edit-dialog") { click_button "Cancel" }
        assert_no_selector "dialog.note-edit-dialog"

        all(".note-box")[1].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"
        assert_equal "Second note", find("dialog.note-edit-dialog textarea").value

        find("dialog.note-edit-dialog textarea").set("Updated second note")
        within("dialog.note-edit-dialog") { click_button "Save" }

        assert_no_selector "dialog.note-edit-dialog"
        assert_equal "Existing note", @note.reload.body
        assert_equal "Updated second note", other_note.reload.body
      end

      should "keep the dialog open when switching to another note while the first note is being deleted" do
        other_note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Second note") }
        visit post_path(@post)

        delete_request = nil
        stub_browser_request("**/notes/#{@note.id}.json") { |route| delete_request = route }

        all(".note-box")[0].hover
        find(".note-body").click
        within("dialog.note-edit-dialog") { accept_confirm { click_button "Delete" } }

        all(".note-box")[1].hover
        find(".note-body").click
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"

        delete_request.continue
        assert_selector ".note-box", count: 1
        assert_selector "dialog.note-edit-dialog .dialog-title", text: "Editing note ##{other_note.id}"
      end

      should "save changes to the note" do
        find(".note-edit-dialog textarea").set("Updated note")
        within(".note-edit-dialog") { click_button "Save" }

        assert_no_selector ".note-edit-dialog"
        assert_equal "Updated note", @note.reload.body
      end

      should "show the server's error message when saving the note fails" do
        RateLimiter.any_instance.stubs(:limit!).raises(RateLimiter::RateLimitError)
        within(".note-edit-dialog") { click_button "Save" }

        assert_notice "Error: You're doing that too fast. Wait a minute and try again."
        assert_selector ".note-edit-dialog"
      end

      should "show the save error right away and not replace it with the preview's error" do
        pending_preview = nil
        stub_browser_request("**/notes/preview.json") { |route| pending_preview = route }
        stub_browser_request("**/notes/#{@note.id}.json", &:abort)
        within(".note-edit-dialog") { click_button "Save" }

        assert_notice "Error: Couldn't save the note. Try again."
        assert_selector ".note-edit-dialog button:not([disabled])", text: "Save"
        pending_preview.abort

        assert_selector ".note-body", text: "Preview failed", visible: :all
        assert_notice "Error: Couldn't save the note. Try again."
      end

      should "escape the server's error message" do
        stub_browser_request("**/notes/#{@note.id}.json", status: 422, json: { message: "<b>x</b>" })
        within(".note-edit-dialog") { click_button "Save" }

        assert_notice "Error: <b>x</b>"
      end

      should "show the server's error message when previewing the note fails" do
        find(".note-edit-dialog textarea").hover
        assert_no_selector ".note-body", visible: true

        RateLimiter.any_instance.stubs(:limit!).raises(RateLimiter::RateLimitError)
        within(".note-edit-dialog") { click_button "Preview" }

        assert_notice "Unable to preview note: You're doing that too fast. Wait a minute and try again."
        assert_selector ".note-body", text: "Preview failed"
      end

      should "show an error when the preview request fails without a response" do
        find(".note-edit-dialog textarea").hover
        assert_no_selector ".note-body", visible: true

        stub_browser_request("**/notes/preview.json", &:abort)
        within(".note-edit-dialog") { click_button "Preview" }

        assert_notice "Unable to preview note: Try again."
        assert_selector ".note-body", text: "Preview failed"
      end

      should "show an error and keep the note when deleting it fails" do
        RateLimiter.any_instance.stubs(:limit!).raises(RateLimiter::RateLimitError)
        within(".note-edit-dialog") { accept_confirm { click_button "Delete" } }

        assert_notice "Error: You're doing that too fast. Wait a minute and try again."
        assert_selector ".note-edit-dialog"
        assert_selector ".note-box"
        assert_equal true, @note.reload.is_active?
      end

      should "show the validation errors when the note can't be deleted" do
        @note.x = @post.image_width + 1
        as(@user) { @note.save!(validate: false) }
        within(".note-edit-dialog") { accept_confirm { click_button "Delete" } }

        assert_notice "Error: Note must be inside the image"
        assert_selector ".note-box"
        assert_equal true, @note.reload.is_active?
      end

      should "delete the note" do
        within(".note-edit-dialog") do
          accept_confirm do
            click_button "Delete"
          end
        end

        assert_no_selector ".note-box"
        assert_not @note.reload.is_active?
      end
    end

    context "a note whose body looks like JSON" do
      should "show a JSON object as written in the edit dialog" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: '{"a": 1}') }
        visit post_path(@post)
        open_note_edit_dialog

        assert_equal '{"a": 1}', find(".note-edit-dialog textarea").value
      end

      should "show null as written in the edit dialog" do
        as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "null") }
        visit post_path(@post)
        open_note_edit_dialog

        assert_equal "null", find(".note-edit-dialog textarea").value
      end
    end

    context "moving and resizing a note" do
      setup do
        as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Existing note") }
        visit post_path(@post)
        assert_selector ".note-box"
      end

      should "move the note when it's dragged" do
        mouse_drag(".note-box", dx: 30, dy: 20)

        x, y, w, h, scale = note_position
        assert_in_delta 200 + (30 / scale), x, 1
        assert_in_delta 200 + (20 / scale), y, 1
        assert_equal [100, 80], [w, h]
        assert_selector ".note-box.unsaved"
        assert_no_selector ".note-box.movable"
      end

      should "keep the note inside the image when it's dragged past the edge" do
        # Drag to the top left corner of the viewport, past the image's edge. Firefox in Playwright doesn't send mouse
        # events outside the viewport, so the drag would never end.
        box = find(".note-box").with_playwright_element_handle(&:bounding_box)
        mouse_drag(".note-box", dx: 1 - (box["x"] + (box["width"] / 2)), dy: 1 - (box["y"] + (box["height"] / 2)))

        assert_equal [0, 0, 100, 80], note_position.take(4)
      end

      should "resize the note when the bottom right corner is dragged" do
        mouse_drag(".note-resize-handle-se", dx: 30, dy: 20)

        x, y, w, h, scale = note_position
        assert_equal [200, 200], [x, y]
        assert_in_delta 100 + (30 / scale), w, 1
        assert_in_delta 80 + (20 / scale), h, 1
      end

      should "resize the note when it's dragged from the outer edge of its bottom right corner" do
        box = find(".note-box").with_playwright_element_handle(&:bounding_box)

        page.driver.with_playwright_page do |playwright_page|
          playwright_page.mouse.move(box["x"] + box["width"] - 1, box["y"] + box["height"] - 1)
          playwright_page.mouse.down
          playwright_page.mouse.move(box["x"] + box["width"] + 29, box["y"] + box["height"] + 19, steps: 5)
          playwright_page.mouse.up
        end

        x, y, w, h, scale = note_position
        assert_equal [200, 200], [x, y]
        assert_in_delta 100 + (30 / scale), w, 1
        assert_in_delta 80 + (20 / scale), h, 1
      end

      should "resize the note without moving its bottom right corner when the top left corner is dragged" do
        mouse_drag(".note-resize-handle-nw", dx: -30, dy: -20)

        x, y, w, h, scale = note_position
        assert_in_delta 200 - (30 / scale), x, 1
        assert_in_delta 200 - (20 / scale), y, 1
        assert_in_delta 300, x + w, 1
        assert_in_delta 280, y + h, 1
      end

      should "select the note when it's clicked without dragging" do
        find(".note-box").click

        assert_selector ".note-box.movable"
        assert_no_selector ".note-box.unsaved"
      end
    end

    context "a link to a note" do
      setup do
        @note = as(@user) { create(:note, post: @post, x: 10, y: 10, width: 50, height: 50, body: "Existing note") }
      end

      should "highlight the note" do
        visit post_path(@post, anchor: "note-#{@note.id}")

        assert_selector ".note-box.note-box-highlighted", count: 1
      end

      should "still let the notes be toggled when the linked note is deleted" do
        deleted_note = as(@user) { create(:note, post: @post, x: 100, y: 100, width: 50, height: 50, body: "Deleted note", is_active: false) }
        visit post_path(@post, anchor: "note-#{deleted_note.id}")
        assert_selector ".note-box", count: 1

        find("#image").click
        assert_selector ".note-container.hide-notes"
      end
    end

    context "an embedded note with text styled as visible" do
      setup do
        as(@user) do
          @post.update!(has_embedded_notes: true)
          create(:note, post: @post, x: 10, y: 10, width: 100, height: 50, body: '<span style="visibility: visible !important">Embedded text</span>')
        end
        visit post_path(@post)
      end

      should "hide the text when the notes are hidden, so that clicking it shows the notes again" do
        box = find(".note-box span", text: "Embedded text").with_playwright_element_handle(&:bounding_box)

        find("#image").click
        assert_selector ".note-container.hide-notes"

        page.driver.with_playwright_page do |playwright_page|
          playwright_page.mouse.click(box["x"] + (box["width"] / 2), box["y"] + (box["height"] / 2))
        end
        assert_no_selector ".note-container.hide-notes"

        # Move the mouse off the note first, so hovering it again fires a mouseenter event.
        find("#image").hover
        find(".note-box span", text: "Embedded text").hover
        assert_selector ".note-body", text: "Click to edit"
      end
    end

    context "an embedded note that is hidden while it's being edited" do
      setup do
        as(@user) do
          @post.update!(has_embedded_notes: true)
          create(:note, post: @post, x: 150, y: 120, width: 100, height: 60, body: '<div class="note-box-attributes" style="transform: rotate(30deg)">Rotated</div>')
        end
        visit post_path(@post)
      end

      should "show the note's body below the note when it's previewed" do
        note_box = find(".note-box").with_playwright_element_handle(&:bounding_box)
        open_note_edit_dialog
        hide_notes
        find(".note-preview-button").click

        body_box = find(".note-body").with_playwright_element_handle(&:bounding_box)
        assert_operator body_box["x"], :>=, note_box["x"]
        assert_operator body_box["y"], :>=, note_box["y"] + (note_box["height"] / 2)
      end

      should "not move the note when it's resized with the keyboard" do
        find(".note-box").click
        hide_notes
        page.driver.with_playwright_page { |playwright_page| playwright_page.keyboard.press("Shift+ArrowDown") }

        assert_selector ".note-box.unsaved", visible: :all
        assert_equal [150, 120, 100, 61], note_position.take(4)
      end
    end

    context "translation mode" do
      should "turn off when the link in the notice is clicked" do
        visit post_path(@post)
        assert_no_navigation { click_link "Add note" }
        assert_selector "body.mode-translation"

        assert_no_navigation { click_link "Turn translation mode off" }
        assert_no_selector "body.mode-translation"
      end

      should "only show the Mark as translated form while it's on" do
        visit post_path(@post)
        assert_hidden "#mark-as-translated-section"

        send_global_key("n")
        assert_visible "#mark-as-translated-section"

        send_global_key("n")
        assert_hidden "#mark-as-translated-section"
      end

      should "open the new note page in a new tab when Add note is ctrl+clicked" do
        visit post_path(@post)
        new_window = window_opened_by { find_link("Add note").click(:control) }

        assert_no_selector "body.mode-translation"
        within_window(new_window) { assert_selector "h1", text: "New Note" }
      end
    end
  end
end

class NotesMobileSystemTest < ApplicationSystemTestCase
  run_in :chromium, **MOBILE

  # Drag a finger by (dx, dy) pixels with real touch events, starting from the center of the element matching the CSS selector.
  def touch_drag(selector, dx:, dy:)
    page.execute_script("arguments[0].scrollIntoView({ block: \"center\" })", find(selector))
    box = find(selector).with_playwright_element_handle(&:bounding_box)
    x = box["x"] + (box["width"] / 2)
    y = box["y"] + (box["height"] / 2)

    page.driver.with_playwright_page do |playwright_page|
      cdp = playwright_page.context.new_cdp_session(playwright_page)
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchStart", touchPoints: [{ x: x, y: y }] })
      (1..5).each do |step|
        sleep 0.02
        cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchMove", touchPoints: [{ x: x + (dx * step / 5), y: y + (dy * step / 5) }] })
      end
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchEnd", touchPoints: [] })
    end
  end

  # The note's [x, y, width, height] in image pixels.
  def note_position #: Array[Integer]
    page.evaluate_script("(() => { const note = Array.from(Danbooru.Note.notes)[0]; return [note.x, note.y, note.w, note.h]; })()")
  end

  context "Notes on a touchscreen:" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      # The post needs a real image, so the image is shrunk to fit the screen.
      @post = create(:post_with_file, tag_string: "touhou")
      fast_signin @user
    end

    should "create a note when dragging on the image in translation mode" do
      visit post_path(@post)
      click_link "Add note"
      touch_drag("#image", dx: 60, dy: 40)

      assert_selector ".note-box.unsaved", count: 1
    end

    should "move a note when it's dragged in translation mode" do
      as(@user) { create(:note, post: @post, x: 10, y: 10, width: 40, height: 40, body: "Existing note") }
      visit post_path(@post)
      click_link "Add note"
      touch_drag(".note-box", dx: 20, dy: 10)

      x, y, w, h = note_position
      assert_operator x, :>, 10
      assert_operator y, :>, 10
      assert_equal [40, 40], [w, h]
    end

    should "open the note edit dialog without horizontal overflow" do
      as(@user) { create(:note, post: @post, x: 10, y: 10, width: 40, height: 40, body: "Existing note") }
      visit post_path(@post)
      find(".note-box").click
      find(".note-body").click

      assert_selector "dialog.note-edit-dialog"
      overflow = page.evaluate_script(<<~JS)
        (() => {
          const content = document.querySelector("dialog.note-edit-dialog .dialog-content");
          return {
            page: [document.documentElement.scrollWidth, document.documentElement.clientWidth],
            content: [content.scrollWidth, content.clientWidth],
          };
        })()
      JS

      assert_operator overflow["page"][0], :<=, overflow["page"][1], "Page overflowed horizontally: #{overflow["page"]}"
      assert_operator overflow["content"][0], :<=, overflow["content"][1], "Dialog content overflowed horizontally: #{overflow["content"]}"
    end

    should "show the note's body when it's tapped, and hide it when it's tapped again" do
      as(@user) { create(:note, post: @post, x: 10, y: 10, width: 100, height: 100, body: "Existing note") }
      visit post_path(@post)

      find(".note-box").with_playwright_element_handle(&:tap_point)
      assert_selector ".note-body", text: "Existing note"

      find(".note-box").with_playwright_element_handle(&:tap_point)
      assert_no_selector ".note-body"
    end

    should "not go to the previous post when dragging sideways on the image in translation mode" do
      create(:post, tag_string: "touhou")
      visit post_path(@post, q: "touhou")
      click_link "Add note"

      assert_no_navigation do
        touch_drag("#image", dx: 150, dy: 0)
        sleep 0.5
      end
      assert_selector ".note-box.unsaved", count: 1
    end
  end
end
