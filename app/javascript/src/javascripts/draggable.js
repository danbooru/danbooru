// Triggers `drag:start`, `drag:move`, and `drag:stop` events on an element when it's dragged with a mouse, finger, or pen.
export default class Draggable {
  // How far in pixels the pointer has to move before pressing on the element starts dragging it. This keeps small
  // movements while clicking or tapping from counting as drags.
  static THRESHOLD = 3;

  // @param element [Element, jQuery] the element to drag.
  // @param canDrag [Function] called with the pointerdown event. Return false to not start a drag.
  constructor(element, { canDrag = () => true } = {}) {
    this.element = element instanceof jQuery ? element.get(0) : element;
    this.canDrag = canDrag;
    this.startEvent = null; // The pointerdown event, or null if the pointer isn't pressed.
    this.dragging = false; // True once the pointer has moved far enough to count as a drag.
    this.pendingMove = null; // The latest pointermove event that hasn't been handled yet.

    $(this.element).on("pointerdown.danbooru", event => this.onPointerDown(event));
  }

  onPointerDown(startEvent) {
    if (startEvent.button !== 0 || !startEvent.originalEvent.isPrimary || !this.canDrag(startEvent)) {
      return; // Ignore right-clicks, multi-touch gestures, and drags the caller doesn't want.
    }

    this.startEvent = startEvent;
    this.dragging = false;
    this.element.setPointerCapture(startEvent.pointerId);
    startEvent.preventDefault();

    let namespace = `drag-${startEvent.pointerId}`;
    $(document.body).on(`pointermove.${namespace}`, event => this.queuePointerMove(event));
    $(document.body).on(`pointerup.${namespace} pointercancel.${namespace}`, event => this.onPointerUp(event));
  }

  // Handle only the latest pointermove event in each frame.
  queuePointerMove(moveEvent) {
    if (moveEvent.pointerId !== this.startEvent.pointerId) {
      return; // Don't let another finger's move replace the dragging pointer's.
    }

    if (this.pendingMove === null) {
      requestAnimationFrame(() => this.flushPointerMove());
    }

    this.pendingMove = moveEvent;
  }

  flushPointerMove() {
    let moveEvent = this.pendingMove;
    this.pendingMove = null;

    if (moveEvent !== null) {
      this.onPointerMove(moveEvent);
    }
  }

  onPointerMove(moveEvent) {
    let movement = {
      x: moveEvent.clientX - this.startEvent.clientX,
      y: moveEvent.clientY - this.startEvent.clientY,
    };

    if (!this.dragging && Math.hypot(movement.x, movement.y) < Draggable.THRESHOLD) {
      return;
    } else if (!this.dragging) {
      this.dragging = true;
      $(this.element).addClass("dragging");
      $(this.element).trigger("drag:start", [this.startEvent, this]);
    }

    $(this.element).trigger("drag:move", [moveEvent, movement, this]);
    moveEvent.preventDefault();
  }

  onPointerUp(endEvent) {
    if (endEvent.pointerId !== this.startEvent.pointerId) {
      return; // Ignore multi-touch gestures.
    }

    // The pointer can be released before the next frame, so handle the last move before ending the drag.
    this.flushPointerMove();
    $(document.body).off(`.drag-${endEvent.pointerId}`);
    this.startEvent = null;

    if (this.dragging) {
      this.dragging = false;
      $(this.element).removeClass("dragging");
      $(this.element).trigger("drag:stop", [endEvent, this]);
      endEvent.preventDefault();
      this.ignoreNextClick();
    }
  }

  // The browser sends a click when a drag ends. Ignore it, so that dragging something doesn't also click it.
  ignoreNextClick() {
    const ignoreClick = (event) => event.stopPropagation();
    window.addEventListener("click", ignoreClick, { capture: true, once: true });
    setTimeout(() => window.removeEventListener("click", ignoreClick, { capture: true }));
  }
}
