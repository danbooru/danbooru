require "application_system_test_case"

class NotesSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox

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

  # @return [Array<Integer>] the note's [x, y, width, height] in image pixels, and the scale of the image on the screen.
  def note_position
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

  context "Notes:" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @post = create(:post, tag_string: "tagme")
      fast_signin @user
    end

    context "creating a note" do
      setup do
        visit post_path(@post)
        click_link "Add note"
        draw_note(x: 50, y: 50, width: 100, height: 80)
        open_note_edit_dialog
      end

      should "show the note edit dialog" do
        assert_selector ".note-edit-dialog", text: "Creating new note"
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

        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/notes.json", ->(route, _request) { route.abort })
          within(".note-edit-dialog") { click_button "Save" }
          assert_notice(/Couldn't save the note/)
          playwright_page.unroute("**/notes.json")
        end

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

    context "a note smaller than the save button" do
      setup do
        as(@user) { create(:note, post: @post, x: 200, y: 200, width: 10, height: 10, body: "Small note") }
        visit post_path(@post)
      end

      should "still be draggable after it's moved" do
        mouse_drag(".note-box", dx: 30, dy: 20)
        x, y, = note_position
        mouse_drag(".note-box", dx: 30, dy: 20)

        assert_operator note_position[0], :>, x
        assert_operator note_position[1], :>, y
      end
    end

    context "an unsaved embedded note at the top edge of the image" do
      setup do
        @post = create(:post, has_embedded_notes: true)
        as(@user) { create(:note, post: @post, x: 100, y: 0, width: 100, height: 80, body: "Existing note") }
        visit post_path(@post)
        mouse_drag(".note-box", dx: 20, dy: 0)
      end

      should "show the whole save button" do
        clipped = evaluate_script(<<~JS)
          (() => {
            const button = document.querySelector(".note-box-save-button").getBoundingClientRect();
            const element = document.elementFromPoint(button.left + (button.width / 2), button.top + 1);
            return element.closest(".note-box-save-button") === null;
          })()
        JS

        assert_equal(false, clipped)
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

    context "an existing note" do
      setup do
        @note = as(@user) { create(:note, post: @post, x: 50, y: 50, width: 100, height: 80, body: "Existing note") }
        visit post_path(@post)
        open_note_edit_dialog
      end

      should "show the note edit dialog" do
        assert_selector ".note-edit-dialog", text: "Editing note ##{@note.id}"
      end

      should "save changes to the note" do
        find(".note-edit-dialog textarea").set("Updated note")
        within(".note-edit-dialog") { click_button "Save" }

        assert_no_selector ".note-edit-dialog"
        assert_equal "Updated note", @note.reload.body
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
        @note = as(@user) { create(:note, post: @post, x: 200, y: 200, width: 100, height: 80, body: "Existing note") }
        visit post_path(@post)
        assert_selector ".note-box"
      end

      should "save the moved note when the save button is clicked" do
        assert_no_selector ".note-box-save-button", visible: true
        mouse_drag(".note-box", dx: 30, dy: 20)
        find(".note-box-save-button").click

        assert_no_selector ".note-box.unsaved"
        assert_no_selector ".note-box-save-button", visible: true
        assert_no_selector ".note-edit-dialog"
        x, y, = note_position
        assert_operator x, :>, 200
        assert_equal [x, y, 100, 80, "Existing note"], [@note.reload.x, @note.y, @note.width, @note.height, @note.body]
      end

      should "show a spinner on the save button while the note is saving" do
        mouse_drag(".note-box", dx: 30, dy: 20)

        page.driver.with_playwright_page do |playwright_page|
          requests = Queue.new
          playwright_page.route("**/notes/*.json", ->(route, _request) { requests << route })
          find(".note-box-save-button").click

          assert_selector ".note-box-save-button .spinner-icon", visible: true
          requests.pop.continue
          playwright_page.unroute("**/notes/*.json")
        end

        assert_no_selector ".note-box.unsaved"
      end

      should "show an error and let the note be saved again if saving with the save button fails" do
        mouse_drag(".note-box", dx: 30, dy: 20)

        page.driver.with_playwright_page do |playwright_page|
          playwright_page.route("**/notes/*.json", ->(route, _request) { route.abort })
          find(".note-box-save-button").click
          assert_notice(/Couldn't save the note/)
          playwright_page.unroute("**/notes/*.json")
        end

        assert_selector ".note-box.unsaved"
        assert_no_selector ".note-box-save-button .spinner-icon", visible: true
        find(".note-box-save-button").click

        assert_no_selector ".note-box.unsaved"
        assert_operator @note.reload.x, :>, 200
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

    context "translation mode" do
      should "open the edit dialog when the save button of a new note is clicked" do
        visit post_path(@post)
        click_link "Add note"
        draw_note(x: 50, y: 50, width: 100, height: 80)
        find(".note-box-save-button").click

        assert_selector ".note-edit-dialog", text: "Creating new note"
        assert_no_selector ".note-box-save-button", visible: true
      end

      should "turn off when the link in the notice is clicked" do
        visit post_path(@post)
        assert_no_navigation { click_link "Add note" }
        assert_selector "body.mode-translation"

        assert_no_navigation { click_link "Turn translation mode off" }
        assert_no_selector "body.mode-translation"
      end
    end
  end
end

class NotesMobileSystemTest < ApplicationSystemTestCase
  run_in :mobile_chromium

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

  # @return [Array<Integer>] the note's [x, y, width, height] in image pixels.
  def note_position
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

    should "save a moved note when the save button is tapped" do
      note = as(@user) { create(:note, post: @post, x: 10, y: 10, width: 40, height: 40, body: "Existing note") }
      visit post_path(@post)
      click_link "Add note"
      touch_drag(".note-box", dx: 20, dy: 10)
      find(".note-box-save-button").with_playwright_element_handle(&:tap_point)

      assert_no_selector ".note-box.unsaved"
      assert_operator note.reload.x, :>, 10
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
