import Draggable from "./draggable";
import Notice from "./notice";

// Makes the direct children of a container reorderable by dragging. On mouse/pen, dragging starts immediately;
// on touchscreens, pressing and holding an item starts a drag so normal swipes still scroll the page.
export default class Sortable {
  // Distance from the top or bottom edge of the viewport where auto-scrolling starts (in pixels).
  static SCROLL_ZONE = 60;

  // Maximum auto-scroll speed (in pixels per frame at ~60fps).
  static SCROLL_SPEED = 15;

  // How long a finger must hold still on an item before starting a touch drag (ms: long enough to distinguish from
  // a quick tap or scroll, short enough to feel responsive).
  static LONG_PRESS_DELAY = 200;

  // Maximum finger movement allowed during a long-press before treating the gesture as a scroll (in pixels).
  static TOUCH_MOVE_TOLERANCE = 10;

  // @param container [Element, jQuery, String] The container whose direct child items can be reordered.
  // @param options [Object]
  // @param options.items [String] Selector for direct child items (default "li").
  constructor(container, { items = "li" } = {}) {
    this.$container = $(container);
    if (!this.$container.length) {
      return;
    }

    this.items = items;
    this.$dragging = null;
    this.$placeholder = null;
    this.originalNext = null; // Sibling originally after `$dragging`, so Escape can restore its position.
    this.pointer = null; // Latest pointer coordinates in viewport space, used by the auto-scroll loop.
    this.offset = null; // Grab offset inside the dragged item so it stays anchored under the pointer.
    this.scrollFrame = null;

    this.$container.children(this.items).each((_, item) => this.initializeItem(item));
  }

  // Wire up mouse/pen dragging (via Draggable) and touch long-press dragging for a single sortable item.
  initializeItem(item) {
    const $item = $(item);
    $item.addClass("sortable-item");

    // Mouse and pen drag immediately via Draggable; touch uses long-press below so normal swipes scroll the page.
    new Draggable($item, {
      canDrag: event => event.originalEvent.pointerType !== "touch",
    });

    $item.on("drag:start.danbooru", (event, startEvent) => this.onDragStart($item, startEvent));
    $item.on("drag:move.danbooru", (event, moveEvent) => this.onDragMove(moveEvent));
    $item.on("drag:stop.danbooru", () => this.onDragStop());

    item.addEventListener("touchstart", event => this.onTouchStart($item, event), { passive: true });
  }

  // Start a long-press timer on touchstart. If the finger moves past TOUCH_MOVE_TOLERANCE before the timer fires,
  // cancel it so the browser scrolls normally; otherwise lift the item and prevent scrolling while dragging.
  onTouchStart($item, startEvent) {
    if (startEvent.touches.length !== 1 || this.$dragging) {
      return;
    }

    const startTouch = { x: startEvent.touches[0].clientX, y: startEvent.touches[0].clientY };
    const controller = new AbortController();
    let dragging = false;

    const timer = setTimeout(() => {
      dragging = true;
      this.onDragStart($item, { clientX: startTouch.x, clientY: startTouch.y });
    }, Sortable.LONG_PRESS_DELAY);

    const cleanup = () => {
      clearTimeout(timer);
      controller.abort();
    };

    const onTouchMove = moveEvent => {
      const touch = moveEvent.touches[0];
      if (!touch) {
        return;
      }

      if (!dragging) {
        if (Math.hypot(touch.clientX - startTouch.x, touch.clientY - startTouch.y) > Sortable.TOUCH_MOVE_TOLERANCE) {
          cleanup();
        }
        return;
      }

      moveEvent.preventDefault();
      this.onDragMove({ clientX: touch.clientX, clientY: touch.clientY });
    };

    const onTouchEnd = endEvent => {
      const wasDragging = dragging;
      cleanup();

      if (wasDragging) {
        endEvent.preventDefault(); // Don't follow links inside the thumbnail when dropping it.
        this.onDragStop();
      }
    };

    // Suppress the browser's long-press context menu / image save sheet while holding or dragging an item.
    const { signal } = controller;
    window.addEventListener("touchmove", onTouchMove, { passive: false, signal });
    window.addEventListener("touchend", onTouchEnd, { signal });
    window.addEventListener("touchcancel", onTouchEnd, { signal });
    window.addEventListener("contextmenu", event => event.preventDefault(), { signal });
  }

  // Lift the dragged item out of flow and leave a same-sized placeholder in its spot.
  onDragStart($item, startEvent) {
    const rect = $item.get(0).getBoundingClientRect();
    this.originalNext = $item.get(0).nextElementSibling;
    this.offset = { x: startEvent.clientX - rect.left, y: startEvent.clientY - rect.top };
    this.pointer = { x: startEvent.clientX, y: startEvent.clientY };

    this.$placeholder = $(document.createElement($item.get(0).tagName))
      .addClass("sortable-placeholder")
      .css({ width: rect.width, height: rect.height })
      .insertBefore($item);

    // `.sortable-dragging` sets `position: fixed; z-index: 999` so the lifted item follows the pointer above the grid.
    this.$dragging = $item;
    $item.addClass("sortable-dragging").css({
      left: rect.left,
      top: rect.top,
      width: rect.width,
      height: rect.height,
    });

    $(document).on("keydown.danbooru.sortable", event => {
      if (event.key === "Escape") {
        event.preventDefault();
        this.cancelDrag();
      }
    });

    this.startAutoScroll();
  }

  // Move the lifted item with the pointer and update the placeholder's slot in the list.
  onDragMove(moveEvent) {
    if (!this.$dragging) {
      return;
    }

    this.pointer = { x: moveEvent.clientX, y: moveEvent.clientY };
    this.$dragging.css({
      left: moveEvent.clientX - this.offset.x,
      top: moveEvent.clientY - this.offset.y,
    });

    this.updatePlaceholder(moveEvent.clientX, moveEvent.clientY);
  }

  // Abort an in-progress drag and snap the item back to where it started.
  cancelDrag() {
    if (!this.$dragging) {
      return;
    }

    if (this.originalNext) {
      this.$placeholder.insertBefore(this.originalNext);
    } else {
      this.$placeholder.appendTo(this.$container);
    }

    this.onDragStop();
  }

  // Drop the lifted item into the placeholder's spot and clean up drag state and inline styles.
  onDragStop() {
    if (!this.$dragging) {
      return;
    }

    $(document).off("keydown.danbooru.sortable");
    cancelAnimationFrame(this.scrollFrame);
    this.scrollFrame = null;

    this.$dragging.insertBefore(this.$placeholder);
    this.$placeholder.remove();
    this.$dragging.removeClass("sortable-dragging").css({
      left: "",
      top: "",
      width: "",
      height: "",
    });

    this.$dragging = null;
    this.$placeholder = null;
    this.originalNext = null;
    this.pointer = null;
    this.offset = null;
  }

  // Move the placeholder before or after whichever sibling item is currently under the pointer.
  updatePlaceholder(clientX, clientY) {
    const container = this.$container.get(0);
    const dragging = this.$dragging.get(0);
    const placeholder = this.$placeholder.get(0);
    // Use `elementsFromPoint` instead of `pointer-events: none` so WebKit keeps pointer capture on the dragged item.
    const item = document.elementsFromPoint(clientX, clientY).find(el => (
      el.parentElement === container && el.matches(this.items) && el !== dragging && el !== placeholder
    ));

    if (item) {
      const rect = item.getBoundingClientRect();
      // Compare against the sibling's horizontal midpoint so moving the placeholder shifts the sibling out from under
      // the pointer, avoiding oscillation between before/after.
      const before = clientX < rect.left + (rect.width / 2);

      if (before && placeholder.nextElementSibling !== item) {
        this.$placeholder.insertBefore(item);
      } else if (!before && placeholder.previousElementSibling !== item) {
        this.$placeholder.insertAfter(item);
      }
      return;
    }

    // If dragging past the first or last item (including into surrounding empty space), move to the start or end.
    const siblings = this.$container.children(`${this.items}:not(.sortable-dragging):not(.sortable-placeholder)`);
    const first = siblings.first().get(0);
    const last = siblings.last().get(0);

    if (first && placeholder !== container.firstElementChild) {
      const rect = first.getBoundingClientRect();
      if (clientY < rect.top || (clientY <= rect.bottom && clientX < rect.left)) {
        this.$placeholder.prependTo(this.$container);
        return;
      }
    }

    if (last && placeholder !== container.lastElementChild) {
      const rect = last.getBoundingClientRect();
      if (clientY > rect.bottom || (clientY >= rect.top && clientX > rect.right)) {
        this.$placeholder.appendTo(this.$container);
      }
    }
  }

  // Scroll the window while dragging near the top or bottom edge of the viewport, faster the closer the pointer gets
  // to the edge, and re-run hit-testing as new rows scroll underneath.
  startAutoScroll() {
    const step = () => {
      if (!this.$dragging || !this.pointer) {
        return;
      }

      const { y } = this.pointer;
      const zone = Sortable.SCROLL_ZONE;
      let dy = 0;

      if (y < zone) {
        dy = -Math.ceil(((zone - y) / zone) * Sortable.SCROLL_SPEED);
      } else if (y > window.innerHeight - zone) {
        dy = Math.ceil(((y - (window.innerHeight - zone)) / zone) * Sortable.SCROLL_SPEED);
      }

      if (dy !== 0) {
        window.scrollBy(0, dy);
        this.updatePlaceholder(this.pointer.x, this.pointer.y);
      }

      this.scrollFrame = requestAnimationFrame(step);
    };

    this.scrollFrame = requestAnimationFrame(step);
  }
}

$(() => {
  $(".sortable-component").each((_, element) => new Sortable(element));
});

// The forms for ordering the posts in a pool or favorite group.
$(document).on("ajax:error", "#ordering-form", () => Notice.error("Couldn't save the order. Try again."));
