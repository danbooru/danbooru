import Alpine from "@alpinejs/csp";
import uniq from "lodash/uniq";
import { splitWords } from "./utility";

// The tag box used to edit a post's tags. See TagEditorComponent.
export default class TagEditor {
  // The tag counter shows how close a post is to this many tags, since posts with fewer are probably undertagged.
  static TAG_COUNT_GOAL = 20;

  // Only call this on pages with a tag editor, after Alpine has started.
  // @param {Element|Document} container - The element to look for the tag editor in.
  // @returns {TagEditor} The first tag editor in the container.
  static find(container = document) {
    return container.querySelector(".tag-editor").tagEditor;
  }

  // @param {HTMLElement} root - The `.tag-editor` element.
  constructor(root) {
    this.root = root;
    this.textarea = root.querySelector("textarea");
    this.tagCount = 0;
  }

  initialize() {
    this.root.tagEditor = this;
    this.updateTagCount();

    // Autocomplete triggers input events with jQuery's `trigger`, which only calls jQuery handlers.
    $(this.textarea).on("input.danbooru", () => this.updateTagCount());
  }

  // @returns {String} The text of the tag box.
  get tagString() {
    return this.textarea.value;
  }

  // @param {String} tagString - The new text of the tag box.
  setTagString(tagString) {
    this.textarea.value = tagString;
    this.updateTagCount();
    $(this.textarea).trigger("danbooru:tag-string-changed"); // Setting the value doesn't fire an input event.
  }

  // Focus the tag box with the caret at the end, and scroll it into view.
  focus() {
    $(this.textarea).selectEnd();
    this.scrollIntoView();
  }

  scrollIntoView() {
    this.textarea.scrollIntoView({ block: "nearest" });
  }

  get focused() {
    return document.activeElement === this.textarea;
  }

  closeAutocomplete() {
    $(this.textarea).data("uiAutocomplete").close();
  }

  // @returns {Array<String>} The distinct tags in the tag box, lowercased.
  get tagNames() {
    return uniq(splitWords(this.tagString.toLowerCase()));
  }

  // The count is stored instead of computed in a getter because Alpine can't see changes to the textarea's value.
  updateTagCount() {
    this.tagCount = this.tagNames.length;
  }

  // @returns {String} The text of the tag counter, e.g. "3 / 20 tags".
  get tagCountText() {
    return `${this.tagCount} / ${TagEditor.TAG_COUNT_GOAL} tags`;
  }

  // The tag at the caret, or the one before it if the caret is between tags, or the first tag if it's before them.
  //
  //   "abc de|f"   => "def"
  //   "abc |def"   => "def"
  //   "abc def |"  => "def"
  //   "| abc def"  => "abc"
  //
  // @returns {String} The tag, or "" if the tag box is empty.
  get currentTag() {
    let { value, selectionStart } = this.textarea;
    let before = value.substring(0, selectionStart);
    let after = value.substring(selectionStart);
    let tag = before.split(/\s/).at(-1) + after.match(/^\S*/)[0];

    return tag || splitWords(before).at(-1) || splitWords(after)[0] || "";
  }

  // Add the tag to the end of the tag box, or remove every copy of it if it's already there, ignoring case. Setting the
  // value leaves the caret at the end.
  //
  //   toggleTag("solo") on "1girl SOLO\nsolo  touhou" => "1girl \n touhou "
  //
  // @param {String} tag - The tag name, e.g. "1girl".
  toggleTag(tag) {
    let value = this.tagString;
    let name = tag.toLowerCase();

    if (this.tagNames.includes(name)) {
      // Split into words and the whitespace between them, so removing words keeps the whitespace around them.
      value = value.split(/(\s+)/).filter(word => word.toLowerCase() !== name).join("");
    } else {
      value = `${value} ${tag}`;
    }

    this.setTagString(value.trim().replace(/ +/g, " ") + " ");
  }
}

// The tag editor. Used as `x-data="tagEditorComponent($root)"`.
Alpine.data("tagEditorComponent", (root) => ({
  editor: new TagEditor(root),
}));
