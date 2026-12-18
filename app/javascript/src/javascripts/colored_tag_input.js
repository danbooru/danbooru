import Alpine from "@alpinejs/csp";
import { wordAtCaret } from "./utility";

// Colors the tags in a tag textarea by category, and strikes through deprecated tags.
//
// A textarea can't color parts of its text, so its text is made transparent, and drawn again in colors by an overlay
// behind it. The overlay copies the textarea's font, padding, size, and scroll position, so the text lines up.
export default class ColoredTagInput {
  // Post tags, search tags, and related tags.
  static TAG_LIST_SELECTOR = ["#tag-list", "#tag-box", "#related-tags-container"]
    .map(list => `${list} [data-tag-name][data-is-deprecated][class*='tag-type-']`)
    .join(", ");

  // The styles that decide where the text is drawn and where it wraps.
  static COPIED_STYLES = [
    "fontFamily", "fontSize", "fontStyle", "fontWeight", "lineHeight", "letterSpacing", "wordSpacing", "tabSize",
    "textIndent", "textTransform", "whiteSpace", "overflowWrap", "wordBreak", "direction", "borderRadius",
    "paddingTop", "paddingBottom", "paddingLeft", "borderTopWidth", "borderRightWidth", "borderBottomWidth",
    "borderLeftWidth",
  ];

  // @param root [HTMLElement] The `.colored-tag-input` div, holding the textarea and the overlay.
  // @param options [Object] See TagEditorComponent#colored_tag_input_options.
  constructor(root, { maxTags, maxTagLength, maxLength, maxLookups, maxUrlLength, categoryPrefixes, metatags }) {
    this.maxTags = maxTags;
    this.maxTagLength = maxTagLength;
    this.maxLength = maxLength;
    this.maxLookups = maxLookups;
    this.maxUrlLength = maxUrlLength;

    let metatagNames = metatags.join("|");
    this.metatagRegexp = new RegExp(`^(?:${metatagNames}):`);
    this.quotedMetatagRegexp = new RegExp(`^-?(?:${metatagNames}):["']`, "i");
    // Matches whitespace, quoted edit metatags (e.g. `pool:"foo bar"`), or regular words.
    this.tokenRegexp = new RegExp(`\\s+|-?(?:${metatagNames}):(?:"(?:[^"\\\\]|\\\\.)*"|'(?:[^'\\\\]|\\\\.)*')|\\S+`, "gi");

    this.categoryPrefixes = categoryPrefixes;
    this.wordRegexp = new RegExp(`^(-?)((?:${Object.keys(this.categoryPrefixes).join("|")}):)?(.*)$`, "i");

    this.wrapper = root;
    this.textarea = root.querySelector("textarea");
    this.overlay = root.querySelector(".colored-tag-input-overlay");

    this.tags = new Map(); // Tag name => `{ category, isDeprecated }`, or null if there's no such tag.
    this.tagNames = new Set(); // The tag names in the textarea when it was last rendered.
    this.renderedValue = null;
    this.lookups = 0;
    this.request = null;

    this.bindEvents();
    this.addTagsFromPage();
    this.syncLayout();
    this.update();
  }

  bindEvents() {
    // Related tags and the quick edit form change the text without an input event, so `danbooru:tag-string-changed`
    // and `focus` also rerender. `blur` and `selectionchange` finish the word being typed, so they trigger lookups.
    $(this.textarea).on({
      "input.colored-tag-input": () => this.update(),
      "scroll.colored-tag-input": () => this.syncScroll(),
      "blur.colored-tag-input selectionchange.colored-tag-input": () => this.fetchTags(),
      "focus.colored-tag-input": () => {
        if (this.addTagsFromPage() || this.textarea.value !== this.renderedValue) {
          this.render();
        }
        this.fetchTags();
      },
      "danbooru:tag-string-changed.colored-tag-input": () => {
        this.addTagsFromPage();
        this.update();
      },
      "danbooru:open-quick-edit.colored-tag-input": () => {
        this.lookups = 0;
      },
      // Use `filter` instead of `some` so every item gets cached.
      "autocompleteresponse.colored-tag-input": (event, ui) => {
        if (ui.content.filter(item => this.addTagFromAutocomplete(item)).length > 0) {
          this.render();
        }
      },
    });

    this.onRelatedTagsUpdated = () => {
      if (this.addTagsFromPage()) {
        this.render();
      }
    };
    $(document).on("danbooru:related-tags-updated.danbooru", this.onRelatedTagsUpdated);

    this.resizeObserver = new ResizeObserver(() => this.syncLayout());
    this.resizeObserver.observe(this.textarea);
  }

  destroy() {
    this.request?.abort();
    this.resizeObserver.disconnect();
    $(this.textarea).off(".colored-tag-input");
    $(document).off("danbooru:related-tags-updated.danbooru", this.onRelatedTagsUpdated);
  }

  update() {
    this.render();
    this.fetchTags();
  }

  // Redraw the overlay from the textarea's text. Text that's too long to be a tag list is left uncolored.
  render() {
    let { value } = this.textarea;

    if (value.length > this.maxLength) {
      this.disable();
      return;
    }

    let tagNames = new Set();
    let nodes = [];
    let wordCount = 0;

    for (let token of value.match(this.tokenRegexp) ?? []) {
      if (/^\s/.test(token)) {
        nodes.push(token);
        continue;
      }

      if (++wordCount > this.maxTags) {
        this.disable();
        return;
      }

      // Words inside quoted metatags like `pool:"my 1girl pool"` aren't tags.
      if (this.quotedMetatagRegexp.test(token)) {
        nodes.push(token);
        continue;
      }

      let parsed = this.parseWord(token);
      if (parsed.term !== "") {
        tagNames.add(parsed.term.toLowerCase());
      }
      nodes.push(...this.renderWord(parsed));
    }

    // A trailing newline starts a new line in a textarea, but not in a div.
    if (value.endsWith("\n")) {
      nodes.push(" ");
    }

    this.rewrapTextarea();

    // Read the scrollbar width before changing the overlay, to avoid forcing a reflow.
    this.fitScrollbar();
    this.wrapper.classList.remove("colored-tag-input-disabled");
    this.tagNames = tagNames;
    this.renderedValue = value;
    this.overlay.replaceChildren(...nodes);
    this.syncScroll();
  }

  disable() {
    this.wrapper.classList.add("colored-tag-input-disabled");
    this.tagNames = new Set();
    this.renderedValue = null;
    this.overlay.replaceChildren();
  }

  // Split a word the way the server does (see PostEdit#tag and PostEdit#metatag): `-` is the only operator, category
  // prefixes are case-insensitive, and `~` and `(` are part of the tag name.
  //
  // "ART:bkub"  => { operator: "",  category: "ART:", term: "bkub" }
  // "-art:bkub" => { operator: "-", category: "art:", term: "bkub" }
  // "~art:bkub" => { operator: "",  category: "",     term: "~art:bkub" }
  parseWord(word) {
    let [, operator, category = "", term] = word.match(this.wordRegexp);
    return { operator, category, term };
  }

  static span(text, className) {
    let el = document.createElement("span");
    el.className = className;
    el.append(text);
    return el;
  }

  // Color the category prefix by the category it sets, and the tag by its current category. Negated prefixes stay
  // uncolored, because `-art:bkub` only removes bkub.
  //
  // @returns [Array<String, HTMLElement>] The word as text and colored spans, e.g. [<span>art:</span>, "bkub"].
  renderWord({ operator, category, term }) {
    let tag = this.tags.get(term.toLowerCase());
    let setsCategory = category !== "" && operator === "" && term !== "";

    if (!tag && !setsCategory) {
      return [operator + category + term];
    }

    let nodes = [];
    if (operator) {
      nodes.push(operator);
    }

    if (setsCategory) {
      let categoryId = this.categoryPrefixes[category.slice(0, -1).toLowerCase()];
      nodes.push(ColoredTagInput.span(category, `tag-type-${categoryId}`));
    } else if (category) {
      nodes.push(category);
    }

    if (tag) {
      let className = tag.isDeprecated ? `tag-type-${tag.category} line-through` : `tag-type-${tag.category}`;
      nodes.push(ColoredTagInput.span(term, className));
    } else {
      nodes.push(term);
    }

    return nodes;
  }

  syncLayout() {
    let style = window.getComputedStyle(this.textarea);
    ColoredTagInput.COPIED_STYLES.forEach(name => { this.overlay.style[name] = style[name]; });

    this.paddingRight = parseFloat(style.paddingRight);
    this.borderWidth = parseFloat(style.borderLeftWidth) + parseFloat(style.borderRightWidth);

    // offsetTop and offsetWidth round to whole pixels, which puts the text a pixel off at fractional positions.
    let textareaRect = this.textarea.getBoundingClientRect();
    let wrapperRect = this.wrapper.getBoundingClientRect();
    this.overlay.style.top = `${textareaRect.top - wrapperRect.top}px`;
    this.overlay.style.left = `${textareaRect.left - wrapperRect.left}px`;
    this.overlay.style.width = `${textareaRect.width}px`;
    this.overlay.style.height = `${textareaRect.height}px`;

    this.fitScrollbar();
    this.syncScroll();
  }

  // Leave room for the textarea's scrollbar, so the text wraps at the same place. Checked on every render, because the
  // scrollbar appears when the text gets long, without the textarea changing size.
  fitScrollbar() {
    // `offsetWidth` and `clientWidth` are rounded, so round `borderWidth` too, or fractional zoom adds 1px of padding.
    let scrollbarWidth = Math.max(0, this.textarea.offsetWidth - this.textarea.clientWidth - Math.round(this.borderWidth));
    let paddingRight = `${this.paddingRight + scrollbarWidth}px`;
    if (this.overlay.style.paddingRight !== paddingRight) {
      this.overlay.style.paddingRight = paddingRight;
    }
  }

  // Safari doesn't rewrap a textarea after text is deleted, so force it to by changing a style that affects wrapping.
  // `text-indent` doesn't change the textarea's size, so it doesn't trigger the ResizeObserver.
  rewrapTextarea() {
    this.textarea.style.textIndent = "1px";
    void this.textarea.offsetHeight;
    this.textarea.style.textIndent = "";
  }

  syncScroll() {
    this.overlay.scrollTop = this.textarea.scrollTop;
    this.overlay.scrollLeft = this.textarea.scrollLeft;
  }

  // Look up the tag names we haven't seen yet in /tags.json, one request at a time.
  async fetchTags() {
    if (this.request) {
      return;
    }

    let batch = this.nextBatch();
    if (batch.length === 0) {
      return;
    }

    this.lookups += batch.length;

    let params = {
      search: { name_space: batch.join(" ") },
      only: "name,category,post_count,is_deprecated,aliased_tag[category,post_count,is_deprecated]",
      limit: batch.length,
    };
    this.request = $.get("/tags.json", params);
    let tags = await this.request.catch(() => null);
    this.request = null;

    // Names that weren't found, or whose lookup failed, aren't looked up again, so a broken server gets each name at
    // most once. Autocomplete may have found some of them during the request, so don't overwrite those.
    batch.filter(name => !this.tags.has(name)).forEach(name => this.tags.set(name, null));

    // Don't look up the rest until the next edit, or after `destroy` aborts the request.
    if (!Array.isArray(tags)) {
      return;
    }

    // Empty tags (e.g. old typos) stay uncolored, but deprecated tags stay struck through even when empty.
    let needsRender = false;
    tags.forEach(tag => {
      let resolved = tag.aliased_tag ?? tag;
      if (resolved.post_count > 0 || resolved.is_deprecated) {
        if (this.cacheTag(tag.name, { category: resolved.category, isDeprecated: resolved.is_deprecated })) {
          needsRender = true;
        }
      }
    });

    if (needsRender) {
      this.render();
    }
    this.fetchTags(); // Look up the rest, if they didn't fit in one URL or were typed during the request.
  }

  // The word being typed is skipped, so half-typed tags like "hatsu" aren't looked up until the next word is started
  // or the textarea loses focus.
  nextBatch() {
    let remaining = this.maxLookups - this.lookups;
    if (remaining <= 0) {
      return [];
    }

    let typedTagName = this.typedTagName();
    let batch = [];
    let urlLength = 0;

    for (let name of this.tagNames) {
      if (batch.length >= remaining) {
        break;
      }
      if (name === typedTagName || this.tags.has(name) || !this.canBeTag(name)) {
        continue;
      }

      // Each name takes its encoded length in the URL, plus a "+" between names.
      urlLength += encodeURIComponent(name).length + 1;
      if (urlLength > this.maxUrlLength) {
        break;
      }
      batch.push(name);
    }

    return batch;
  }

  // @returns [String, null] The tag name the caret is in, e.g. "hatsune_miku" for "1girl hatsu|ne_miku", or null if
  //   the textarea isn't focused or text is selected.
  typedTagName() {
    let { selectionStart, selectionEnd } = this.textarea;
    if (document.activeElement !== this.textarea || selectionStart !== selectionEnd) {
      return null;
    }

    let [before, after] = wordAtCaret(this.textarea);
    return this.parseWord(before + after).term.toLowerCase();
  }

  // Tag names are printable ASCII and can't start with an edit metatag prefix (see TagNameValidator).
  canBeTag(name) {
    return /^[!-~]+$/.test(name) && name.length <= this.maxTagLength && !this.metatagRegexp.test(name);
  }

  // @returns [Boolean] Whether a tag currently in the textarea just gained a color and needs a rerender.
  cacheTag(name, tag) {
    let needsRender = tag !== null && !this.tags.get(name) && this.tagNames.has(name);
    this.tags.set(name, tag);
    return needsRender;
  }

  // Remember the tags in the page's tag lists, e.g.:
  //
  //   <li class="tag-type-4" data-tag-name="hatsune_miku" data-is-deprecated="false">
  //
  // AI tags can include metatags like `rating:s`, which aren't tags.
  //
  // @returns [Boolean] Whether a tag in the textarea needs a rerender.
  addTagsFromPage() {
    let needsRender = false;

    document.querySelectorAll(ColoredTagInput.TAG_LIST_SELECTOR).forEach(element => {
      let category = element.className.match(/(?:^|\s)tag-type-(\d+)(?:\s|$)/)?.[1];
      if (category !== undefined && this.canBeTag(element.dataset.tagName)) {
        let tag = { category: Number(category), isDeprecated: element.dataset.isDeprecated === "true" };
        if (this.cacheTag(element.dataset.tagName, tag)) {
          needsRender = true;
        }
      }
    });

    return needsRender;
  }

  // Remember a tag (and its alias antecedent, if any) shown in autocomplete, e.g.:
  //
  //   <li data-autocomplete-type="tag-word" data-autocomplete-category="4" data-autocomplete-is-deprecated="false">
  //
  // @returns [Boolean] Whether a tag in the textarea needs a rerender.
  addTagFromAutocomplete(item) {
    let type = item.html.attr("data-autocomplete-type");
    let category = item.html.attr("data-autocomplete-category");
    let isDeprecated = item.html.attr("data-autocomplete-is-deprecated");
    let value = item.value.toLowerCase();

    // Metatags like `rating:general` or `ai:bkub` aren't tags, so don't look them up.
    if (!type?.startsWith("tag") || /^(?:ai|unaliased):/.test(value)) {
      return this.cacheTag(value, null);
    }

    if (!/^\d+$/.test(category) || isDeprecated === undefined) {
      return false;
    }

    let tag = { category: Number(category), isDeprecated: isDeprecated === "true" };
    let needsRender = this.cacheTag(value, tag);

    // Other types put `/abbr`, autocorrected typos, or wiki other names in `.autocomplete-antecedent`.
    if (type === "tag-alias" || type === "tag-word") {
      let antecedent = item.html.find(".autocomplete-antecedent").text().trim().replace(/ /g, "_").toLowerCase();
      if (antecedent !== "" && this.cacheTag(antecedent, tag)) {
        needsRender = true;
      }
    }

    return needsRender;
  }
}

Alpine.data("coloredTagInput", (root, options) => ({
  input: new ColoredTagInput(root, options),
  destroy() {
    this.input.destroy();
  },
}));
