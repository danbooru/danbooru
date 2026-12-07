import Alpine from "@alpinejs/csp";
import uniq from "lodash/uniq";
import { splitWords } from "./utility";

// The tag box used to edit a post's tags. See TagEditorComponent.
export default class TagEditor {
  // The tag counter shows how close a post is to this many tags, since posts with fewer are probably undertagged.
  static TAG_COUNT_GOAL = 20;

  // @param {HTMLElement} root - The `.tag-editor` element.
  constructor(root) {
    this.textarea = root.querySelector("textarea");
    this.tagCount = 0;
  }

  initialize() {
    this.updateTagCount();

    // Autocomplete and the related tags change the tag box with jQuery's `trigger`, which only calls jQuery handlers.
    $(this.textarea).on("input.danbooru danbooru:update-tag-counter.danbooru", () => this.updateTagCount());
  }

  // @returns {String} The text of the tag box.
  get tagString() {
    return this.textarea.value;
  }

  // The count is stored instead of computed in a getter because Alpine can't see changes to the textarea's value.
  updateTagCount() {
    this.tagCount = uniq(splitWords(this.tagString.toLowerCase())).length;
  }

  // @returns {String} The text of the tag counter, e.g. "3 / 20 tags".
  get tagCountText() {
    return `${this.tagCount} / ${TagEditor.TAG_COUNT_GOAL} tags`;
  }
}

// The tag editor. Used as `x-data="tagEditorComponent($root)"`.
Alpine.data("tagEditorComponent", (root) => ({
  editor: new TagEditor(root),
}));
