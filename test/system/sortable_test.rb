require "application_system_test_case"

module SortableTestHelper
  # @return [Array<Integer>] the post IDs in their current DOM order.
  def ordered_post_ids(name = "pool[post_ids][]")
    all(".sortable-component li.sortable-item").map { |li| li.find("input[name='#{name}']", visible: :all).value.to_i }
  end

  # @return [Hash] the element's bounding box on the screen, with keys "x", "y", "width", and "height".
  def element_box(element)
    element.with_playwright_element_handle(&:bounding_box)
  end

  # Click "Update" and wait for the page to reload after the order is saved.
  def save_order
    page.execute_script("document.body.dataset.unsaved = 'true'")
    click_button "Update"
    assert_no_selector "body[data-unsaved]"
  end

  # Drag `from_element` to the target `(to_x, to_y)` coordinates with the mouse.
  def mouse_drag_to(from_element, to_x:, to_y:)
    box = element_box(from_element)
    from_x = box["x"] + (box["width"] / 2)
    from_y = box["y"] + (box["height"] / 2)

    page.driver.with_playwright_page do |playwright_page|
      playwright_page.mouse.move(from_x, from_y)
      playwright_page.mouse.down
      playwright_page.mouse.move(to_x, to_y, steps: 10)
      sleep 0.05
      playwright_page.mouse.up
    end
  end
end

class SortableSystemTest < ApplicationSystemTestCase
  run_in :chromium, :firefox, :webkit

  include SortableTestHelper

  context "Sortable" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @posts = create_list(:post, 3)
      fast_signin @user
    end

    should "reorder posts in a pool by dragging and save the new order" do
      pool = as(@user) { create(:pool, post_ids: @posts.map(&:id)) }
      visit edit_pool_order_path(pool)

      assert_selector "ul.sortable-component li.sortable-item", count: 3
      items = all(".sortable-component li.sortable-item")
      target = element_box(items[2])

      # Drag the first post past the right half of the last post.
      mouse_drag_to(items[0], to_x: target["x"] + (target["width"] * 0.75), to_y: target["y"] + (target["height"] / 2))

      assert_current_path edit_pool_order_path(pool)
      assert_equal [@posts[1].id, @posts[2].id, @posts[0].id], ordered_post_ids

      save_order
      assert_equal [@posts[1].id, @posts[2].id, @posts[0].id], pool.reload.post_ids
    end

    should "reorder posts in a favorite group by dragging and save the new order" do
      favgroup = as(@user) { create(:favorite_group, creator: @user, post_ids: @posts.map(&:id)) }
      visit edit_favorite_group_order_path(favgroup)

      assert_selector "ul.sortable-component li.sortable-item", count: 3
      items = all(".sortable-component li.sortable-item")
      target = element_box(items[0])

      # Drag the last post before the left half of the first post.
      mouse_drag_to(items[2], to_x: target["x"] + (target["width"] * 0.25), to_y: target["y"] + (target["height"] / 2))

      assert_current_path edit_favorite_group_order_path(favgroup)
      save_order
      assert_equal [@posts[2].id, @posts[0].id, @posts[1].id], favgroup.reload.post_ids
    end

    should "not open a post when it's clicked" do
      pool = as(@user) { create(:pool, post_ids: @posts.map(&:id)) }
      visit edit_pool_order_path(pool)
      page.execute_script("window.addEventListener('click', e => { window.clickCanceled = e.defaultPrevented; e.preventDefault(); })")

      find(".sortable-component li.sortable-item:first-child .post-preview-image").click
      assert_equal true, page.evaluate_script("window.clickCanceled")
    end

    should "move an item to the start or end when dropped into empty space before the first or after the last item" do
      pool = as(@user) { create(:pool, post_ids: @posts.map(&:id)) }
      visit edit_pool_order_path(pool)

      assert_selector "ul.sortable-component li.sortable-item", count: 3
      items = all(".sortable-component li.sortable-item")
      last_box = element_box(items[2])

      mouse_drag_to(items[0], to_x: last_box["x"] + last_box["width"] + 100, to_y: last_box["y"] + (last_box["height"] / 2))
      assert_equal [@posts[1].id, @posts[2].id, @posts[0].id], ordered_post_ids

      items = all(".sortable-component li.sortable-item")
      first_box = element_box(items[0])
      mouse_drag_to(items[2], to_x: first_box["x"] + (first_box["width"] / 2), to_y: first_box["y"] - 20)
      assert_equal @posts.map(&:id), ordered_post_ids
    end

    should "cancel a drag and restore the original order when Escape is pressed" do
      pool = as(@user) { create(:pool, post_ids: @posts.map(&:id)) }
      visit edit_pool_order_path(pool)

      assert_selector "ul.sortable-component li.sortable-item", count: 3
      items = all(".sortable-component li.sortable-item")
      from_box = element_box(items[0])
      target_box = element_box(items[2])

      page.driver.with_playwright_page do |playwright_page|
        playwright_page.mouse.move(from_box["x"] + (from_box["width"] / 2), from_box["y"] + (from_box["height"] / 2))
        playwright_page.mouse.down
        playwright_page.mouse.move(target_box["x"] + (target_box["width"] * 0.75), target_box["y"] + (target_box["height"] / 2), steps: 10)
      end

      assert_selector ".sortable-item.sortable-dragging"

      page.driver.with_playwright_page do |playwright_page|
        playwright_page.keyboard.press("Escape")
        playwright_page.mouse.up
      end

      assert_equal @posts.map(&:id), ordered_post_ids
    end
  end
end

class SortableMobileSystemTest < ApplicationSystemTestCase
  run_in :mobile_chromium

  include SortableTestHelper

  # Drag a finger from `from_element` to `(to_x, to_y)` using real touch events, optionally holding first for a long press.
  def touch_drag_to(from_element, to_x:, to_y:, hold: 0)
    box = element_box(from_element)
    from_x = box["x"] + (box["width"] / 2)
    from_y = box["y"] + (box["height"] / 2)

    page.driver.with_playwright_page do |playwright_page|
      cdp = playwright_page.context.new_cdp_session(playwright_page)
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchStart", touchPoints: [{ x: from_x, y: from_y }] })
      sleep hold if hold > 0
      (1..10).each do |step|
        sleep 0.02
        x = from_x + ((to_x - from_x) * step / 10.0)
        y = from_y + ((to_y - from_y) * step / 10.0)
        cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchMove", touchPoints: [{ x: x, y: y }] })
      end
      cdp.send_message("Input.dispatchTouchEvent", params: { type: "touchEnd", touchPoints: [] })
    end
  end

  context "Sortable on a touchscreen" do
    setup do
      @user = create(:user, created_at: 1.month.ago)
      @posts = create_list(:post, 3)
      @pool = as(@user) { create(:pool, post_ids: @posts.map(&:id)) }
      fast_signin @user
      visit edit_pool_order_path(@pool)
    end

    should "show the touch hint and reorder posts after a long press" do
      assert_text "Press and hold a post, then drag to reorder."
      assert_selector "ul.sortable-component li.sortable-item", count: 3
      items = all(".sortable-component li.sortable-item")
      target = element_box(items[1])

      touch_drag_to(items[0], to_x: target["x"] + (target["width"] * 0.75), to_y: target["y"] + (target["height"] / 2), hold: 0.3)

      assert_equal [@posts[1].id, @posts[0].id, @posts[2].id], ordered_post_ids

      save_order
      assert_equal [@posts[1].id, @posts[0].id, @posts[2].id], @pool.reload.post_ids
    end

    should "not start dragging on an immediate swipe without holding" do
      assert_selector "ul.sortable-component li.sortable-item", count: 3
      items = all(".sortable-component li.sortable-item")
      target = element_box(items[0])

      touch_drag_to(items[1], to_x: target["x"] + (target["width"] * 0.25), to_y: target["y"] + (target["height"] / 2))

      assert_equal @posts.map(&:id), ordered_post_ids
    end

    should "not open a post when it's tapped" do
      assert_selector "ul.sortable-component li.sortable-item", count: 3
      box = element_box(all(".sortable-component li.sortable-item")[0])
      page.execute_script("window.addEventListener('click', e => { window.clickCanceled = e.defaultPrevented; e.preventDefault(); })")

      page.driver.with_playwright_page do |playwright_page|
        playwright_page.touchscreen.tap_point(box["x"] + (box["width"] / 2), box["y"] + (box["height"] / 2))
      end

      assert_equal true, page.evaluate_script("window.clickCanceled")
    end
  end
end
