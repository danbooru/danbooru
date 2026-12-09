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

  // True on macOS, and on iPads and iPhones, which use Cmd for shortcuts when they have a keyboard.
  static isMac = /Macintosh|iPhone|iPad/.test(navigator.userAgent);

  // Input types that don't take typed text. Every other type, including unknown ones (which browsers treat as text),
  // takes text, so keys typed in it aren't shortcuts. Radio buttons and range sliders aren't listed, because they use
  // the arrow keys.
  static NON_TEXT_INPUT_TYPES = ["button", "checkbox", "color", "file", "image", "reset", "submit"];

  // A promise for the keyboard shortcuts help dialog, once it starts loading.
  static keyboard_shortcuts_dialog = null;

  static initialize() {
    Shortcuts.showMacLabels(document.body);
    $(document).on("dialogcreate.danbooru", event => Shortcuts.showMacLabels(event.target));

    Utility.keydown("s", "scroll_down", Shortcuts.nav_scroll_down);
    Utility.keydown("w", "scroll_up", Shortcuts.nav_scroll_up);
    $(document).on("keydown.danbooru.submit_form", 'input[type="text"], textarea', "ctrl+return meta+return", Shortcuts.submit_form);
    Utility.keydown("esc", "hide_tooltips", Shortcuts.hide_tooltips);
    Utility.keydown("?", "keyboard_shortcuts", Shortcuts.keyboard_shortcuts);

    Shortcuts.initialize_nav_shortcuts();
    Shortcuts.initialize_data_shortcuts();
  }

  // Go to another page with g, then a key from NAV_KEYS. This listens in the capture phase, so it sees the key after
  // g before anything else does, and stops the page's own shortcut for the key, like `f` favoriting the post in `g f`.
  static initialize_nav_shortcuts() {
    const shortcuts = ["g", ...Object.keys(Shortcuts.NAV_KEYS)];
    let prefixPressed = false;
    let timer = null;

    document.addEventListener("keydown", event => {
      const shortcut = Shortcuts.matchShortcut(event, shortcuts, document);

      if (prefixPressed) {
        // Any key ends the prefix, so g, x, p doesn't go to posts. g g doesn't go anywhere.
        prefixPressed = false;
        clearTimeout(timer);

        const id = Shortcuts.NAV_KEYS[shortcut];
        const link = id && document.getElementById(id);
        if (link) {
          link.click();
          event.preventDefault();
        }
      } else if (shortcut === "g") {
        prefixPressed = true;
        timer = setTimeout(() => { prefixPressed = false; }, 1000);
        event.preventDefault();
      }
    }, { capture: true });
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

  // Load the help once, and reuse the dialog afterwards. Pressing ? again while it loads or while it's open reuses the
  // same dialog instead of opening another one.
  static keyboard_shortcuts() {
    Shortcuts.keyboard_shortcuts_dialog ??= $.get("/static/keyboard_shortcuts").then(html => {
      const content = $(html).find("#a-keyboard-shortcuts").children();
      return $("<div>").append(content).dialog({ title: "Keyboard Shortcuts", width: 800, modal: true, autoOpen: false });
    });

    Shortcuts.keyboard_shortcuts_dialog.then(
      dialog => dialog.dialog("open"),
      () => { Shortcuts.keyboard_shortcuts_dialog = null; },
    );
  }

  // @param {KeyboardEvent} event - The keydown event.
  // @param {String} shortcut - A lowercase shortcut, like "a", "?", "esc", or "ctrl+shift+z". "mod" is Cmd on macOS
  //   and Ctrl elsewhere, so "mod+b" is Cmd+B on macOS and Ctrl+B elsewhere.
  // @returns {Boolean} True if the event is the given shortcut.
  static isShortcut(event, shortcut) {
    // Chrome sends keydown events without a key when autofilling forms. Safari sends keyCode 229 instead of setting
    // isComposing while typing with an IME.
    if (event.defaultPrevented || event.isComposing || event.keyCode === 229 || typeof event.key !== "string") {
      return false;
    }

    const modifiers = shortcut.split("+");
    const key = modifiers.pop();

    const isNamedKey = event.key.length > 1;
    // Unicode letters include uncased scripts, like the Hebrew "ג" and Korean "한".
    const isLetter = !isNamedKey && /^\p{Letter}$/u.test(event.key);

    // Match the character the user's keyboard layout types, so "?" works wherever "?" is. For non-Latin letters, like
    // Russian, fall back to the key's position: the D key ("в") counts as "d".
    const positionKey = event.code?.match(/^Key([A-Z])$/)?.[1];
    const typedKey = (isLetter && event.key.charCodeAt(0) > 0x7e && positionKey) || event.key;
    const eventKey = Shortcuts.KEY_NAMES[typedKey] ?? typedKey.toLowerCase();

    // Shift is a modifier for letters and named keys (shift+d, shift+left), but for other keys it's part of the
    // character typed, so "?" is "?" whichever keys the layout uses to type it.
    const shiftKey = event.shiftKey && (isNamedKey || isLetter);

    const isMod = modifiers.includes("mod");
    const ctrlKey = modifiers.includes("ctrl") || (isMod && !Shortcuts.isMac);
    const metaKey = modifiers.includes("meta") || (isMod && Shortcuts.isMac);

    return key === eventKey
      && shiftKey === modifiers.includes("shift")
      && event.ctrlKey === ctrlKey
      && event.altKey === modifiers.includes("alt")
      && event.metaKey === metaKey;
  }

  // On macOS, show the Mac versions of the shortcuts in elements with a `data-mac-title` or `data-mac-text` attribute,
  // like `<a title="Bold (Ctrl+B)" data-mac-title="Bold (⌘B)">`.
  //
  // @param {Element} root - The element to update. HTML added to the page later needs its own call.
  static showMacLabels(root) {
    if (!Shortcuts.isMac) {
      return;
    }

    for (const element of root.querySelectorAll("[data-mac-title]")) {
      element.title = element.dataset.macTitle;
    }

    for (const element of root.querySelectorAll("[data-mac-text]")) {
      element.textContent = element.dataset.macText;
    }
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
  //   * They're pressed in a modal dialog, unless the shortcuts are bound inside that dialog.
  //   * Something else already handled them and called `preventDefault`, like the video player or another shortcut.
  //   * They're pressed while typing with an IME (Japanese, Chinese), like the Enter that confirms the text. Safari
  //     sends keyCode 229 instead of setting isComposing.
  static matchShortcut(event, shortcuts, element) {
    const target = event.target;
    const inEditable = element !== target && target instanceof Element && Shortcuts.isEditable(target);
    const dialog = target instanceof Element ? target.closest(".ui-dialog") : null;
    const isModal = dialog !== null && $(dialog).children(".ui-dialog-content").dialog("instance")?.options.modal;
    const inModalDialog = isModal && !dialog.contains(element);

    if (inEditable || inModalDialog) {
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
