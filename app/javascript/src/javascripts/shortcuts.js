import Utility, { splitWords } from './utility'
import { hideAll } from 'tippy.js';

// Site-wide keyboard shortcuts, and shortcuts for links with a `data-shortcut` attribute. Exposed to userscripts as
// `Danbooru.Shortcuts`, so keep the method names stable.
export default class Shortcuts {
  static NAV_KEYS = {
    p: "nav-posts",
    c: "nav-comments",
    n: "nav-notes",
    a: "nav-artists",
    t: "nav-tags",
    l: "nav-pools",
    w: "nav-wiki",
    f: "nav-forum",
    m: "nav-my-account",
  };

  // Names used in shortcuts for keys whose `event.key` isn't the lowercase name. Other keys use `event.key`, lowercased.
  static KEY_NAMES = {
    Escape: "esc",
    Enter: "return",
    " ": "space",
    ArrowLeft: "left",
    ArrowRight: "right",
    ArrowUp: "up",
    ArrowDown: "down",
  };

  // Input types that don't take typed text. Every other type, including unknown ones (which browsers treat as text),
  // takes text, so keys typed in it aren't shortcuts. Radio buttons and range sliders aren't listed, because they use
  // the arrow keys.
  static NON_TEXT_INPUT_TYPES = ["button", "checkbox", "color", "file", "image", "reset", "submit"];

  static initialize() {
    Utility.keydown("s", "scroll_down", Shortcuts.nav_scroll_down);
    Utility.keydown("w", "scroll_up", Shortcuts.nav_scroll_up);
    $(document).on("keydown.danbooru.submit_form", 'input[type="text"], textarea', "ctrl+return meta+return", Shortcuts.submit_form);
    Utility.keydown("esc", "hide_tooltips", Shortcuts.hide_tooltips);
    Utility.keydown("?", "keyboard_shortcuts", Shortcuts.keyboard_shortcuts);

    Shortcuts.initialize_nav_shortcuts();
    Shortcuts.initialize_data_shortcuts();
  }

  static initialize_nav_shortcuts() {
    let gPressed = false;
    let timer = null;

    $(document).on("keydown.danbooru.nav_prefix", function(event) {
      if ($(event.target).is('input, textarea, select')) return;

      if (!gPressed) {
        if (event.key === "g" && !event.ctrlKey && !event.metaKey && !event.altKey && !event.shiftKey) {
          gPressed = true;
          timer = setTimeout(() => { gPressed = false; }, 1000);
          event.preventDefault();
        }
      } else {
        gPressed = false;
        clearTimeout(timer);

        const id = Shortcuts.NAV_KEYS[event.key];
        if (id) {
          const link = document.getElementById(id);
          if (link) link.click();
          event.preventDefault();
        }
      }
    });
  }

  // Bind keyboard shortcuts to links that have a `data-shortcut="..."` attribute. If multiple links have the
  // same shortcut, then the first link that matches its condition will be triggered by the shortcut.
  //
  // Add `data-shortcut-when="$selector"`, where `selector` is any valid jQuery selector, to make the shortcut
  // active only when the link matches the selector. For example, `data-shortcut-when=":visible"` makes the
  // shortcut apply only when the link is visible.
  static initialize_data_shortcuts() {
    $(document).off("keydown.danbooru.shortcut");

    $("[data-shortcut]").each((_i, element) => {
      const id = $(element).attr("id");
      const keys = $(element).attr("data-shortcut");
      const namespace = `shortcut.${id}`;

      const title = `Shortcut is ${keys.split(/\s+/).join(" or ")}`;
      $(element).attr("title", title);

      Utility.keydown(keys, namespace, event => {
        const elements = $(`[data-shortcut="${keys}"]`);

        for (let i = 0; i < elements.length; i++) {
          const e = elements.get(i);
          const condition = $(e).attr("data-shortcut-when") || "*";

          if ($(e).is(condition)) {
            if ($(e).is('input[type="text"], textarea')) {
              $(e).focus().selectEnd();
            } else {
              e.click();
            }

            event.preventDefault();
            break;
          }
        }
      });
    });
  }

  static submit_form(event) {
    $(event.target).parents("form").find('[type="submit"]').click();
    event.preventDefault();
  }

  static nav_scroll_down() {
    window.scrollBy(0, $(window).height() * 0.15);
  }

  static nav_scroll_up() {
    window.scrollBy(0, $(window).height() * -0.15);
  }

  static hide_tooltips() {
    hideAll({ duration: 0 });
  }

  static keyboard_shortcuts() {
    $.get("/static/keyboard_shortcuts", function(html) {
      let content = $(html).find("#a-keyboard-shortcuts");
      $("<div>").append(content.children()).dialog({
        title: "Keyboard Shortcuts",
        width: 800,
        modal: true,
        close: function() {
          $(this).dialog("destroy");
        },
      });
    });
  }

  // @param {KeyboardEvent} event - The keydown event.
  // @param {String} shortcut - A lowercase shortcut, like "a", "?", "esc", or "ctrl+shift+z".
  // @returns {Boolean} True if the event is the given shortcut.
  static isShortcut(event, shortcut) {
    // Chrome sends keydown events without a key when autofilling forms.
    if (typeof event.key !== "string") {
      return false;
    }

    const modifiers = shortcut.split("+");
    const key = modifiers.pop();

    const isNamedKey = event.key.length > 1;
    const isLetter = !isNamedKey && event.key.toLowerCase() !== event.key.toUpperCase();

    // Match the character the user's keyboard layout types, so "?" works wherever "?" is. For non-Latin letters, like
    // Russian, fall back to the key's position: the D key ("в") counts as "d".
    const positionKey = event.code?.match(/^Key([A-Z])$/)?.[1];
    const typedKey = (isLetter && event.key.charCodeAt(0) > 0x7e && positionKey) || event.key;
    const eventKey = Shortcuts.KEY_NAMES[typedKey] ?? typedKey.toLowerCase();

    // Shift is a modifier for letters and named keys (shift+d, shift+left), but for other keys it's part of the
    // character typed, so "?" is "?" whichever keys the layout uses to type it.
    const shiftKey = event.shiftKey && (isNamedKey || isLetter);

    return key === eventKey
      && shiftKey === modifiers.includes("shift")
      && event.ctrlKey === modifiers.includes("ctrl")
      && event.altKey === modifiers.includes("alt")
      && event.metaKey === modifiers.includes("meta");
  }

  // @param {Element} element - The element that has focus.
  // @returns {Boolean} True if keys pressed in the element are typed into it, like in a text field.
  static isEditable(element) {
    return element.isContentEditable
      || element instanceof HTMLTextAreaElement
      || element instanceof HTMLSelectElement
      || (element instanceof HTMLInputElement && !Shortcuts.NON_TEXT_INPUT_TYPES.includes(element.type));
  }

  // @param {KeyboardEvent} event - The native keydown event.
  // @param {Array<String>} shortcuts - Lowercase shortcuts, like ["a", "left"], ["?"], or ["ctrl+shift+z"].
  // @param {Element|Document} element - The element the shortcuts are bound to.
  // @returns {String|undefined} The shortcut that was pressed, or undefined if none were, or if the key should be
  //   ignored. Keys are ignored when:
  //   * They're typed into a text field or another editable element, unless the shortcuts are bound to that element.
  //   * Something else already handled them and called `preventDefault`, like the video player or another shortcut.
  //   * They're pressed while typing with an IME (Japanese, Chinese), like the Enter that confirms the text. Safari
  //     sends keyCode 229 instead of setting isComposing.
  static matchShortcut(event, shortcuts, element) {
    const target = event.target;
    const inEditable = element !== target && target instanceof Element && Shortcuts.isEditable(target);
    const isComposing = event.isComposing || event.keyCode === 229;

    if (inEditable || isComposing || event.defaultPrevented) {
      return undefined;
    }

    return shortcuts.find(shortcut => Shortcuts.isShortcut(event, shortcut));
  }

  // Wrap keydown handlers whose event data is a space-separated list of shortcuts, like "a left", "?", "esc",
  // "shift+d", or "ctrl+shift+z", so they only run when `matchShortcut` matches. The handler gets the shortcut that
  // was pressed in `event.shortcut`.
  //
  // @param {Object} handleObj - jQuery's record of the handler being bound.
  static wrapHandler(handleObj) {
    if (typeof handleObj.data !== "string") {
      return;
    }

    const shortcuts = splitWords(handleObj.data.toLowerCase());
    const handler = handleObj.handler;

    handleObj.handler = function(event, ...args) {
      event.shortcut = Shortcuts.matchShortcut(event.originalEvent ?? event, shortcuts, this);
      if (event.shortcut === undefined) {
        return undefined;
      }

      return handler.call(this, event, ...args);
    };
  }
}

// Bind keyboard shortcuts with `$(element).on("keydown", selector, "a left", handler)`. See `Shortcuts.wrapHandler`.
$.event.special.keydown = { add: Shortcuts.wrapHandler };

$(document).ready(function() {
  Shortcuts.initialize();
});
