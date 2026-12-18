import { hideAll } from "tippy.js";
import Rails from "@rails/ujs";
import Draggable from "./draggable";
import Notice from "./notice";
import { clamp, isModifiedClick } from "./utility";

// A dialog box that can be moved by dragging its title bar, and resized by dragging its bottom right corner. It doesn't
// block the rest of the page.
export default class Dialog {
  // The smallest size in pixels the dialog can be resized to, unless the screen is smaller. Wide enough for a form's
  // buttons, and tall enough for a few lines of text.
  static MIN_WIDTH = 300;
  static MIN_HEIGHT = 200;

  // How long to wait for a dialog request before giving up (3s: long enough for normal responses, short enough not to
  // leave a link stuck in `loading`).
  static LOAD_TIMEOUT = 3_000;

  // Base z-index for open dialogs (matches dialog_component.scss; above notes, below notices and popups at 9999).
  static BASE_Z_INDEX = 999;

  // Open dialogs in back-to-front stacking order.
  static stack = [];

  // The open dialogs opened with `Dialog.open`, by the path and query string of the URL they were loaded from.
  static opened = new Map();

  // URL keys currently being fetched by `Dialog.load`, so repeated presses don't fire duplicate requests.
  static loading = new Set();

  static initialize() {
    // Open links marked with `data-dialog` via `Dialog.load`, so clicking them while loading or open doesn't send
    // duplicate requests or navigate away (even on links with `data-method`, like Delete post).
    document.addEventListener("click", event => {
      if (event.button || isModifiedClick(event)) {
        return;
      }

      const link = event.target instanceof Element ? event.target.closest("a[data-dialog]") : null;
      if (!link) {
        return;
      }

      const name = link.dataset.dialog === "true" || !link.dataset.dialog ? null : link.dataset.dialog;
      Dialog.load(link.href, { method: link.dataset.method || "GET", name });
      event.preventDefault();
      event.stopPropagation();
    }, true);

    $(document).on("click.danbooru", "dialog.dialog-component button[name=cancel]", event => Dialog.close(event.currentTarget));

    // Don't submit forms in dialogs when Enter is pressed in a text field. Ctrl+Enter submits them instead. The tag edit
    // dialog is still a jQuery UI dialog.
    $(document).on("keydown.danbooru", "dialog.dialog-component form input[type=text], .ui-dialog-content form input[type=text]", event => {
      if (event.key === "Enter" && !event.ctrlKey && !event.metaKey) {
        event.preventDefault();
      }
    });
  }

  // @param element [Element, jQuery, String] A `<dialog>` rendered by DialogComponent, or a selector for one.
  constructor(element) {
    // Move it out of the page's layout, so that its position isn't affected by the elements around it.
    this.$dialog = $(element).appendTo(document.body);
    if (!this.$dialog.length) {
      return;
    }

    this.$dialog.on("click.danbooru", ".dialog-close-button", () => this.close());
    this.$dialog.on("keydown.danbooru", e => this.onKeydown(e));
    this.$dialog.on("submit.danbooru", "form", () => this.close());
    this.$dialog.on("pointerdown.danbooru", event => {
      this.raise();
      // Draggable calls preventDefault() on pointerdown, which prevents the browser from focusing the dialog when its
      // title bar or resize handle is clicked. Focus it manually so Escape closes it.
      if (event.isDefaultPrevented() && !this.dialog.contains(document.activeElement)) {
        this.dialog.focus({ preventScroll: true });
      }
    });
    this.$dialog.on("focusin.danbooru", () => this.raise());
    this.$dialog.on("close.danbooru", () => {
      if (!this.dialog.open) {
        Dialog.stack = Dialog.stack.filter(dialog => dialog !== this);
      }
    });

    this.initializeMoving();
    this.initializeResizing();

    // Lets other code update the new dialog's HTML, like showing Mac shortcuts in its hints.
    this.$dialog.trigger("dialog:create");
  }

  // Open a dialog for a .js.erb response. It's removed when it's closed, so that closed dialogs don't pile up on the
  // page, with their forms' duplicate IDs.
  //
  // Clicking the link again while the dialog is open brings it to the front instead of loading it again, so that
  // clicking Flag twice doesn't open two flag dialogs or lose what was typed (see the click handler below).
  //
  // @param html [String] The dialog's HTML, rendered by DialogComponent.
  // @param url [String] The URL of the request that returned the dialog.
  // @returns {Dialog} The new dialog.
  static open(html, url) {
    const key = Dialog.urlKey(url);
    if (Dialog.opened.get(key)?.dialog.open) {
      return Dialog.opened.get(key).bringToFront(); // Two clicks before the first response arrived.
    }

    const dialog = new Dialog($(html).filter("dialog"));
    Dialog.opened.set(key, dialog);

    // Remove it later, so that a form that's being submitted isn't removed from the page before it's sent.
    dialog.$dialog.on("close.danbooru", () => {
      if (Dialog.opened.get(key) === dialog) {
        Dialog.opened.delete(key);
      }
      setTimeout(() => dialog.$dialog.remove());
    });

    dialog.open();
    return dialog;
  }

  // Load a dialog from a .js.erb page, or bring it to the front if it's already open.
  //
  // @param url [String] The URL of the .js.erb page.
  // @param options [Object]
  // @param options.method [String] The HTTP method to use (default "GET").
  // @param options.name [String] Dialog name for the error notice (e.g. "flag" -> "Error loading flag dialog.").
  static load(url, { method = "GET", name = null } = {}) {
    const key = Dialog.urlKey(url);
    const dialog = Dialog.opened.get(key);

    if (dialog?.dialog.open) {
      dialog.bringToFront();
    } else if (!Dialog.loading.has(key)) {
      Dialog.loading.add(key);

      // Rails.ajax runs JS responses even on HTTP errors (showing server notices); show a fallback notice for network
      // failures or non-JS error pages.
      Rails.ajax({
        url,
        type: method,
        dataType: "script",
        beforeSend: xhr => {
          xhr.timeout = Dialog.LOAD_TIMEOUT;
          return true;
        },
        complete: () => Dialog.loading.delete(key),
        error: (_response, _statusText, xhr) => {
          const contentType = xhr.getResponseHeader("Content-Type") || "";
          if (!contentType.match(/\b(?:java|ecma)script\b/)) {
            Notice.error(name ? `Error loading the ${name} dialog.` : "Error loading dialog.");
          }
        },
      });
    }
  }

  // @param url [String] A full or relative URL.
  // @returns {String} The URL's path and query string, to tell which link a dialog was loaded from.
  static urlKey(url) {
    const { pathname, search } = new URL(url, window.location.href);
    return pathname + search;
  }

  // Close the dialog containing the given element.
  //
  // @param element [Element, jQuery] An element inside the dialog.
  static close(element) {
    $(element).closest("dialog.dialog-component").get(0)?.close();
  }

  get dialog() {
    return this.$dialog.get(0);
  }

  // The smallest height the dialog can be resized to, tall enough to show the title bar and the buttons.
  get minHeight() {
    const height = this.$dialog.find(".dialog-titlebar").outerHeight() + (this.$dialog.find(".dialog-buttons").outerHeight() ?? 0);
    return Math.max(Dialog.MIN_HEIGHT, height + 50);
  }

  set title(title) {
    this.$dialog.find(".dialog-title").text(title);
  }

  open() {
    if (!this.dialog) {
      return;
    }

    // Close popup menus, like the one with the Report button that opened this dialog.
    hideAll({ duration: 0 });

    this.dialog.show();
    this.raise();

    // Put the cursor at the end of a pre-filled field, instead of at the start (e.g. when editing a flag reason).
    this.$dialog.find("[autofocus]").selectEnd();

    // Focus the dialog so keys pressed in it, like Escape, go to the dialog instead of the page.
    if (!this.dialog.contains(document.activeElement)) {
      this.dialog.focus();
    }
  }

  // Move this dialog above other open dialogs without changing DOM order (which would reset scroll positions).
  raise() {
    if (!this.dialog?.open || Dialog.stack.at(-1) === this) {
      return;
    }

    Dialog.stack = Dialog.stack.filter(dialog => dialog !== this && dialog.dialog.open);
    Dialog.stack.push(this);
    Dialog.stack.forEach((dialog, index) => {
      dialog.$dialog.css("z-index", Dialog.BASE_Z_INDEX + index);
    });
  }

  // Move the dialog in front of other dialogs, and focus it.
  //
  // @returns {Dialog} This dialog.
  bringToFront() {
    this.open();
    return this;
  }

  close() {
    this.dialog?.close();
  }

  onKeydown(event) {
    if (event.key === "Escape" && !event.isDefaultPrevented()) {
      this.close();
      event.preventDefault();
    }
  }

  // Move the dialog when its title bar is dragged, without letting it leave the screen.
  initializeMoving() {
    const $titlebar = this.$dialog.find(".dialog-titlebar");
    let start = null;

    new Draggable($titlebar, { canDrag: e => !$(e.target).closest("button").length });

    $titlebar.on("drag:start.danbooru", () => {
      start = this.dialog.getBoundingClientRect();
    });

    $titlebar.on("drag:move.danbooru", (event, moveEvent, { x, y }) => {
      this.$dialog.addClass("dialog-moved").css({
        left: clamp(start.left + x, 0, window.innerWidth - start.width),
        top: clamp(start.top + y, 0, window.innerHeight - start.height),
      });
    });
  }

  // Resize the dialog when its bottom right corner is dragged, without letting it leave the screen.
  initializeResizing() {
    const $handle = this.$dialog.find(".dialog-resize-handle");
    let start = null;

    new Draggable($handle);

    // Keep the top left corner in place while resizing, instead of resizing around the center. Move it back on the
    // screen first if it's partly off the screen, like after a phone is rotated.
    $handle.on("drag:start.danbooru", () => {
      const { left, top, width, height } = this.dialog.getBoundingClientRect();
      start = { left: Math.max(left, 0), top: Math.max(top, 0), width, height };
      this.$dialog.addClass("dialog-moved").css({ left: start.left, top: start.top });
    });

    $handle.on("drag:move.danbooru", (event, moveEvent, { x, y }) => {
      // Dialogs that start out smaller than the minimum size can't be shrunk, but don't jump to the minimum size either.
      // The edge of the screen stops the dialog from growing, but doesn't shrink it, because on iPhones the window
      // shrinks when the page is zoomed in or the keyboard is open, while the dialog doesn't move.
      this.$dialog.css({
        width: clamp(start.width + x, Math.min(Dialog.MIN_WIDTH, start.width), Math.max(window.innerWidth - start.left, start.width)),
        height: clamp(start.height + y, Math.min(this.minHeight, start.height), Math.max(window.innerHeight - start.top, start.height)),
      });
    });
  }
}

$(document).ready(Dialog.initialize);
