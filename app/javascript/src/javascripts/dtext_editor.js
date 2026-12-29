import Autocomplete from "./autocomplete";
import Notice from "./notice";
import Shortcuts from "./shortcuts";
import { emojiMatches, uploadFilesOrURL } from "./utility";
import Alpine from "@alpinejs/csp";
import { computePosition, autoPlacement, inline, shift } from "@floating-ui/dom";
import escape from "lodash/escape";

// @see app/components/dtext_editor_component.rb
export default class DTextEditor {
  // The key bindings for inline markup. These work in both the full editor and the single-line inline editor. "mod" is
  // Cmd on macOS and Ctrl elsewhere. The ones that use Ctrl everywhere would be Cmd+L, Cmd+Shift+[, Cmd+Q, and Cmd+M on
  // macOS, which the browser or macOS keeps for itself.
  static INLINE_KEYS = {
    "mod+b": (editor) => editor.toggleBold(),
    "mod+i": (editor) => editor.toggleItalic(),
    "mod+u": (editor) => editor.toggleUnderline(),
    "mod+s": (editor) => editor.toggleStrikethrough(),
    "mod+k": (editor) => editor.toggleWikiLink(),
    "ctrl+l": (editor) => editor.toggleNamedLink(),
    "ctrl+{": (editor) => editor.toggleSearchLink(),
    "mod+/": (editor) => editor.toggleSpoiler(),
    '"': (editor) => editor.toggleQuotes(),
  }

  // The key bindings that only work in the full editor. Block tags need newlines, which the inline editor's <input>
  // can't hold.
  static BLOCK_KEYS = {
    "ctrl+q": (editor) => editor.toggleQuote(),
    "mod+e": (editor) => editor.toggleExpand(),
    "ctrl+m": (editor) => editor.toggleCode(),
  }

  // The key binding for switching between edit and preview mode. It's handled on the editor's root element instead of
  // the input, so it works in preview mode too.
  static PREVIEW_KEY = "mod+p";

  // The list of URLs that will be converted to DText links when pasted into the editor.
  static SHORTLINKS = new Map([
    [/^\/artists\/(\d+)$/,              (id) => `artist #${id}`],
    [/^\/bulk_update_requests\/(\d+)$/, (id) => `bur #${id}`],
    [/^\/comments\/(\d+)$/,             (id) => `comment #${id}`],
    [/^\/forum_posts\/(\d+)$/,          (id) => `forum #${id}`],
    [/^\/forum_topics\/(\d+)$/,         (id) => `topic #${id}`],
    [/^\/media_assets\/(\d+)$/,         (id) => `asset #${id}`],
    [/^\/notes\/(\d+)$/,                (id) => `note #${id}`],
    [/^\/pools\/(\d+)$/,                (id) => `pool #${id}`],
    [/^\/posts\/(\d+)$/,                (id) => `post #${id}`],
    // /wiki_pages/st._louis_(azur_lane), but not /wiki_pages/touhou.json
    [/^\/wiki_pages\/(?!.*\.(?:json|xml|html)$)(.+)$/, (title) => `[[${title.replace(/_/g, " ")}]]`],
    [/^\/users\/(\d+)$/,                (id) => `user #${id}`],
  ]);

  root = null; // The root <div class="dtext-editor"> element.
  dtext = ""; // The text currently in the editor. This is the raw DText input, not the HTML preview.
  input = null; // The <input> or <textarea> element for DText input.
  autocomplete = null; // The jQuery UI autocomplete instance for the input element.
  mirror = null; // The mirror <div> element, used for tracking the current cursor position.
  mirrorRange = null; // The current selection range in the mirror element.

  mode = "edit"; // The current mode of the editor, either "edit" or "preview".
  uploading = false; // True if the editor is currently uploading files.
  previewLoading = false; // True if the editor is currently loading the preview HTML.
  previewRequest = null; // The latest request for the preview HTML.
  emojiSearch = ""; // The current search term for the emoji picker.

  inline = false; // If true, the editor is in inline mode (only uses a single line <input> field instead of a <textarea>).
  mediaEmbeds = false; // Whether to enable media embeds in the preview.
  domains = []; // The list of the domains for the current site. Used for determining which links belong to the current site.
  previewTimeout = null; // How long to wait for the preview HTML to load, in milliseconds, before giving up. @see DtextEditorComponent::PREVIEW_TIMEOUT_MS

  // @param {HTMLElement} root - The root <div class="dtext-editor"> element of the DText editor.
  constructor(root) {
    this.root = root;
    Shortcuts.showMacLabels(root);
    this.input = root.querySelector("input.dtext, textarea.dtext");
    this.mirror = root.querySelector(".dtext-mirror");
    this.mirrorRange = document.createRange();
  }

  // @param {Boolean} inline - Whether the editor is in inline mode.
  // @param {Boolean} mediaEmbeds - Whether to enable media embeds in the preview.
  // @param {String[]} domains - The list of the domains for the current site.
  // @param {Number} previewTimeout - How long to wait for the preview HTML to load, in milliseconds, before giving up.
  initialize({ inline = false, mediaEmbeds = false, domains = [], previewTimeout } = {}) {
    this.root.editor = this;
    this.inline = inline;
    this.mediaEmbeds = mediaEmbeds;
    this.domains = domains;
    this.previewTimeout = previewTimeout;

    this.initializeAutocomplete();
  }

  // Autocomplete @-mentions and :emoji: references.
  initializeAutocomplete() {
    $(this.input).autocomplete({
      select: (event, ui) => {
        if (ui.item.noResults) {
          this.completeNoResults();
          event.preventDefault();
          return false;
        }

        this.insertAutocompletion(event, ui.item.value, ui.item.html.get(0));
      },
      source: async (_req, respond) => respond(await this.autocompletions()),
      position: { using: () => this.positionAutocompleteMenu() },
      appendTo: $("#page"),
    });

    this.autocomplete = $(this.input).autocomplete("instance");
  }

  // Toggle between "edit" and "preview" modes.
  toggleMode() {
    this.mode = this.mode === "edit" ? "preview" : "edit";

    if (this.editMode) {
      this.previewRequest?.abort();
    }
  }

  // Toggle between edit and preview modes, then focus the input or the preview, so that Ctrl+P can switch back.
  //
  // @param {HTMLElement} preview - The preview element.
  async toggleModeAndFocus(preview) {
    this.toggleMode();
    // focus() does nothing on hidden elements, and x-show shows elements in an animation frame requested on the next
    // tick. Wait for the tick, then for a frame requested after x-show's, so it runs after the element is shown.
    await Alpine.nextTick();
    await new Promise(resolve => requestAnimationFrame(resolve));
    if (this.editMode) {
      this.focus();
    } else {
      preview.focus();
    }
  }

  // @returns {Boolean} True if the editor is in edit mode.
  get editMode() {
    return this.mode === "edit";
  }

  // @returns {Boolean} True if the editor is in preview mode.
  get previewMode() {
    return this.mode === "preview";
  }

  // Count Unicode code points to match Ruby's String#length.
  countCharacters(text) {
    return Array.from(text).length;
  }

  // @returns {Number} The number of media embeds in the editor.
  // @see lib/dtext_rb/ext/dtext/dtext.cpp.rl:247
  get embedCount() {
    return this.dtext.match(/^(\* )?!(post|asset) #\d+(:[ \t]+\S.*)?[ \t]*$/gm)?.length ?? 0;
  }

  // Toggle the specified markup around the currently selected text.
  toggleBold()          { this.toggleInline("[b]", "[/b]"); }
  toggleItalic()        { this.toggleInline("[i]", "[/i]"); }
  toggleUnderline()     { this.toggleInline("[u]", "[/u]"); }
  toggleStrikethrough() { this.toggleInline("[s]", "[/s]"); }
  toggleWikiLink()      { this.toggleInline("[[", "]]"); }
  toggleNamedLink()     { this.toggleInline('"', '":[https://www.example.com]'); }
  toggleSearchLink()    { this.toggleInline("{{", "}}"); }
  toggleSpoiler()       { this.toggleInline("[spoiler]", "[/spoiler]"); }
  insertRule()          { this.insertMarkup("\n[hr]\n"); }
  toggleQuote()         { this.toggleBlock("[quote]", "[/quote]"); }
  toggleExpand()        { this.toggleBlock("[expand]", "[/expand]"); }
  toggleCode()          { this.toggleBlock("[code]", "[/code]"); }
  toggleNoDText()       { this.toggleBlock("[nodtext]", "[/nodtext]"); }

  // Toggle `startTag` and `endTag` around the currently selected text.
  toggleInline(startTag, endTag) {
    let selectedText = this.selectedText;
    let start = this.selectionStart;
    let end = this.selectionEnd;
    let [prefix, suffix] = this.expandedSelection(startTag, endTag);

    // If no text is selected, but we're inside a tag, then remove the nearest surrounding tags.
    if (this.selectedText.length === 0 && prefix.length > 0 && suffix.length > 0) {
      selectedText = `${prefix}${selectedText}${suffix}`;
      this.insertText(selectedText.substring(startTag.length, selectedText.length - endTag.length), start - prefix.length, end + suffix.length);

      // If the tag contained multiple words, select all the text between the tags.
      if (selectedText.match(/\s/)) {
        this.setSelectionRange(start - prefix.length, end + suffix.length - endTag.length - startTag.length);
      // If the tag contained a single word, preserve the cursor position and leave the word unselected.
      } else {
        this.setCursorPosition(start - startTag.length);
      }
    // If the selected text includes the tags, remove them.
    } else if (selectedText.startsWith(startTag) && selectedText.endsWith(endTag)) {
      this.insertText(selectedText.substring(startTag.length, selectedText.length - endTag.length), start, end);
    // If the selected text is immediately surrounded by the tags, remove them.
    } else if (this.input.value.substring(start - startTag.length, end + endTag.length) === `${startTag}${selectedText}${endTag}`) {
      this.insertText(selectedText, start - startTag.length, end + endTag.length);
    // Otherwise, insert the tags around the selected text or the current word.
    } else {
      this.insertMarkup(startTag, endTag);
    }
  }

  toggleBlock(startTag, endTag) {
    this.toggleInline(`\n${startTag}\n`, `\n${endTag}\n`);
  }

  toggleQuotes() {
    if (this.selectedText.trim().length === 0) {
      return false;
    }

    this.insertMarkup('"', '"');
    return true;
  }

  // Insert `startTag` and `endTag` around the currently selected text, or around the current word if no text is
  // selected. Surrounding whitespace is ignored.
  insertMarkup(startTag, endTag = "") {
    let selectedText = this.selectedText;

    // If no text is selected, insert the tags around the current word.
    if (selectedText.length === 0) {
      let prefix = this.selectionPrefix.match(/[a-zA-Z0-9_]*$/)[0] || "";
      let suffix = this.selectionSuffix.match(/^[a-zA-Z0-9_]*/)[0] || "";

      let start = this.selectionStart - prefix.length;
      let end = this.selectionEnd + suffix.length;
      let caret = this.selectionStart + startTag.length;

      selectedText = `${prefix}${suffix}`;
      this.insertText(`${startTag}${selectedText}${endTag}`, start, end);
      this.setCursorPosition(caret);

    // If text is selected, insert the tags around the selected text, ignoring surrounding whitespace.
    } else {
      let start = this.selectionStart + (selectedText.length - selectedText.trimStart().length);
      let end = this.selectionEnd - (selectedText.length - selectedText.trimEnd().length);

      selectedText = selectedText.trim();
      this.insertText(`${startTag}${selectedText}${endTag}`, start, end);
      this.setSelectionRange(start + startTag.length, start + startTag.length + selectedText.length);
    }
  }

  // Handle keyboard shortcuts.
  onKeyDown(event) {
    let shortcut = Object.keys(this.keyBindings).find(key => Shortcuts.isShortcut(event, key));

    if (shortcut) {
      const handled = this.keyBindings[shortcut](this);
      if (handled !== false) {
        event.preventDefault();
      }
    }
  }

  // Switch between edit and preview mode with Ctrl+P, or Cmd+P on macOS, anywhere in the editor.
  //
  // @param {KeyboardEvent} event - The keydown event on the editor's root element.
  // @param {HTMLElement} preview - The preview element.
  onRootKeyDown(event, preview) {
    if (Shortcuts.isShortcut(event, DTextEditor.PREVIEW_KEY)) {
      event.preventDefault();
      this.toggleModeAndFocus(preview);
    }
  }

  // @returns {Object} The key bindings for this editor. The inline editor doesn't have the block ones.
  get keyBindings() {
    if (this.inline) {
      return DTextEditor.INLINE_KEYS;
    } else {
      return { ...DTextEditor.INLINE_KEYS, ...DTextEditor.BLOCK_KEYS };
    }
  }

  // Handle paste events. Convert links to DText format and insert pasted images as embedded media assets.
  onPaste(event) {
    if (event.clipboardData.files.length > 0) {
      this.insertImages(event.clipboardData.files);
      return;
    }

    let text = (event.clipboardData.getData("text") || event.clipboardData.getData("text/uri-list")).trim();
    if (!this.isUrl(text)) {
      return;
    }

    // Make a named link from the selected text, unless it's a URL or spans lines. Line breaks are lost in link text,
    // and a blank line breaks the link.
    // Quotes are escaped, e.g. `say "hi"` => `"say &quot;hi&quot;":[https://example.com]`.
    let selected = this.selectedText.trim();
    if (selected.length > 0 && !this.isUrl(selected) && !/[\r\n]/.test(selected)) {
      let name = selected.replace(/"/g, "&quot;");
      let url = text.replace(/\[/g, "%5B").replace(/\]/g, "%5D");
      let start = this.selectionStart + (this.selectedText.length - this.selectedText.trimStart().length);

      this.insertText(`"${name}":[${url}]`, start, start + selected.length);
      this.setSelectionRange(start + 1, start + 1 + name.length);
      event.preventDefault();
    } else if (this.domains.includes(URL.parse(text).hostname)) {
      this.insertUrl(text);
      event.preventDefault();
    }
  }

  // @param {String} text - The text to check.
  // @returns {Boolean} True if `text` is a valid HTTP(S) URL.
  isUrl(text) {
    let url = URL.parse(text);
    return url !== null && !/\s/.test(text) && ["http:", "https:"].includes(url.protocol);
  }

  // Insert a URL. If the URL is a full link (e.g. "https://example.com/posts/123"), it will be converted to a shortlink (e.g. "post #123").
  insertUrl(text) {
    let url = URL.parse(text);
    let path = decodeURIComponent(url.pathname);
    let [regex, formatter] = DTextEditor.SHORTLINKS.entries().find(([regex, _formatter]) => path.match(regex)) || [];
    let dtext = formatter?.(path.match(regex)[1]);

    if (dtext) {
      this.insertText(dtext);
    } else {
      this.insertText(text);
    }
  }

  // Insert the specified text, replacing the text between the `start` and `end` positions (by default, the currently selected text).
  insertText(text, start = this.selectionStart, end = this.selectionEnd) {
    let selected = this.selectionStart !== this.selectionEnd;

    this.focus();

    if (start !== this.selectionStart || end !== this.selectionEnd) {
      this.setSelectionRange(start, end);
    }

    if (text.length > 0) {
      // Use execCommand so that the undo history is updated.
      let success = document.execCommand("insertText", false, text);
      if (!success) {
        // insertText is not supported by the browser.
        // Fall back to setRangeText.
        this.input.setRangeText(text, start, end, "select");
        if (!selected) {
          this.setSelectionRange(start + text.length, start + text.length);
        }
      }
    }

    // Select the new text if the replaced text was previously selected.
    if (selected) {
      this.setSelectionRange(start, start + text.length);
    }
  }

  // Insert text for a block-level element. Ensures the text is on its own line.
  insertBlockText(text) {
    // Prepend newlines if we're not at the start of a line.
    if (!/(^|\n)\s*$/.test(this.selectionPrefix)) {
      text = `\n${text}`;
    }

    // Append newlines if we're not at the end of a line.
    if (!/^\s*(\n|$)/.test(this.selectionSuffix)) {
      text = `${text}\n`;
    }

    this.insertText(text);
  }

  // Upload a list of files or a URL and insert the resulting images as embedded media assets (e.g. `* !asset #123`).
  //
  // @param {String|File[]} filesOrURL - The list of files or the URL to upload.
  // @param {String} size - Whether to insert the images as a gallery of thumbnail images ("small") or as full-size images ("large").
  // @param {String} caption - The caption to use for the images.
  async insertImages(filesOrURL, size = "small", caption = "") {
    if (!this.mediaEmbeds) {
      return;
    }

    try {
      let prefix = size === "small" ? "* " : "";
      let suffix = caption.length > 0 ? `: ${caption}` : "";

      this.uploading = true;
      Danbooru.Shortcuts.hide_tooltips(); // Hide the insert image menu.
      let upload = await uploadFilesOrURL(filesOrURL);
      this.uploading = false;

      let failed = upload.upload_media_assets.filter(uma => uma.status === "failed");
      let dtext = upload.upload_media_assets.filter(uma => uma.status !== "failed").map(uma => {
        if (uma.media_asset.post) {
          return `${prefix}!post #${uma.media_asset.post.id}${suffix}`;
        } else {
          return `${prefix}!asset #${uma.media_asset.id}${suffix}`;
        }
      }).join("\n");

      this.insertBlockText(dtext);

      if (failed.length > 0) {
        let errors = escape(failed.map(uma => uma.error).join("; "));
        Notice.error(`${failed.length} of ${upload.upload_media_assets.length} files couldn't be uploaded: ${errors}`);
      }
    } catch (error) {
      Notice.error(error.message);
    } finally {
      this.uploading = false;
    }
  }

  // Insert the emoji at the current cursor position.
  insertEmoji(emoji) {
    this.insertText(`:${emoji}:`);
    Danbooru.Shortcuts.hide_tooltips();
  }

  // @returns {Boolean} True if the given emoji matches the current search term in the emoji picker.
  emojiMatches(emoji) {
    return emojiMatches(emoji, this.emojiSearch);
  }

  // @returns {Boolean} True if the editor is currently loading (either uploading files or loading the preview).
  get loading() {
    return this.uploading || this.previewLoading;
  }

  // Set the focus to the input element.
  focus() {
    this.input.focus();
  }

  // @returns {Number} The start position of the currently selected text. If no text is selected, this is the position of the cursor.
  get selectionStart() {
    return this.input.selectionStart;
  }

  // @returns {Number} The end position of the currently selected text. If no text is selected, this is the position of the cursor.
  get selectionEnd() {
    return this.input.selectionEnd;
  }

  // @param {Number} start - The start position of the selected text.
  // @param {Number} end - The end position of the selected text.
  setSelectionRange(start, end) {
    this.input.setSelectionRange(start, end);
  }

  // @param {Number} position - The position to set the cursor to in the text.
  setCursorPosition(position) {
    this.setSelectionRange(position, position);
  }

  // @returns {String} The currently selected text in the <textarea> element.
  get selectedText() {
    return this.input.value.substring(this.selectionStart, this.selectionEnd);
  }

  // @returns {String} The text before the current selection.
  get selectionPrefix() {
    return this.input.value.substring(0, this.selectionStart);
  }

  // @returns {String} The text after the current selection.
  get selectionSuffix() {
    return this.input.value.substring(this.selectionEnd);
  }

  // @returns {String} The line of text before the current selection.
  get selectionPrefixLine() {
    return this.selectionPrefix.split(/[\r\n]+/).at(-1) || "";
  }

  // @returns {String} The line of text after the current selection.
  get selectionSuffixLine() {
    return this.selectionSuffix.split(/[\r\n]+/).at(0) || "";
  }

  // @returns {Array} The current selection expanded outwards to include the nearest start and end tags on the current line (if present).
  expandedSelection(startTag, endTag) {
    let prefix = "";
    let suffix = "";
    let prefixLine = this.selectionPrefixLine;
    let suffixLine = this.selectionSuffixLine;

    let start = prefixLine.lastIndexOf(startTag);
    if (start !== -1 && start > prefixLine.lastIndexOf(endTag)) {
      prefix = prefixLine.substring(start);
    }

    let end = suffixLine.indexOf(endTag);
    if (end !== -1 && (end < suffixLine.indexOf(startTag) || suffixLine.indexOf(startTag) === -1)) {
      suffix = suffixLine.substring(0, end + endTag.length);
    }

    return [prefix, suffix];
  }

  // @returns {Object} - The autocompletion type and context for the current word, if it's autocompleteable, or nothing if the word can't be autocompleted.
  get autocompletionQuery() {
    return this.getTag() ??
           this.getTagQuery() ??
           this.getEmoji() ??
           this.getMention() ??
           {};
  }

  // @returns {Object} - The autocompletion query for a wiki link (e.g. `[[touhou`), or null if the cursor isn't inside one.
  getTag() {
    // Look for "[[" right before the cursor, then grab whatever's been typed after it so far.
    // Example: "foo [[touho" -> lhs is "[[", prefix is "touho"
    let match = this.selectionPrefixLine.match(/(?<lhs>\[\[)(?<prefix>[^\[\]\|]+?)$/);
    if (!match) {
      return null;
    }

    let label = "";
    let prefix = match.groups.prefix;
    let fullPrefix = `${match.groups.lhs}${prefix}`;
    let suffix = "";
    let fullSuffix = "";

    // Look for the rest of the tag name after the cursor, followed by the closing "]]". There can also be a
    // "|label" part right before the "]]", for links that show custom text.
    // Example: "touho]]" -> suffix is "touho"
    // Example: "touho|Touhou Project]]" -> suffix is "touho", label is "|Touhou Project"
    if (match = this.selectionSuffixLine.match(/^(?<suffix>[^\[\]\|]*?)(?<label>\|[^\]]*?)?\]\]/)) {
      suffix = match.groups.suffix;
      fullSuffix = match[0];
      label = match.groups.label || "";
    // There's no closing "]]" on this line, so just grab the rest of the word after the cursor instead.
    } else if (match = this.selectionSuffixLine.match(/^\S*/)) {
      suffix = match[0];
      fullSuffix = suffix;
    }

    return {
      type: "tag",
      term: `${prefix}${suffix}`.toLowerCase(),
      fullTerm: `${fullPrefix}${fullSuffix}`,
      prefix,
      fullPrefix,
      formatCompletion: (_word, properName) => `[[${properName}${label}]]`
    };
  }

  // @returns {Object} - The autocompletion query for a search link (e.g. `{{-1gi`), or null if the cursor isn't inside one.
  getTagQuery() {
    // Look for "{{" before the cursor. `word` is the tag being typed, and `lhs` is the "{{" plus any tags before it.
    // Example: "{{1girl -1gi" -> lhs is "{{1girl ", word is "-1gi"
    let match = this.selectionPrefixLine.match(/(?<lhs>\{\{[^\{\}\|]*?)(?<word>\S*)$/);
    if (!match) {
      return null;
    }

    let label = "";
    let lhs = match.groups.lhs;
    let { operator, category, term: prefix } = Autocomplete.parseTerm(match.groups.word);
    let fullPrefix = `${lhs}${operator}${category}${prefix}`;
    let suffix = "";
    let fullSuffix = "";

    // Look for the rest of the tag name after the cursor, followed by the closing "}}". There can also be a
    // "|label" part right before the "}}", for links that show custom text.
    // Example: "1girl}}" -> suffix is "1girl"
    // Example: "1girl|solo}}" -> suffix is "1girl", label is "|solo"
    if (match = this.selectionSuffixLine.match(/^(?<suffix>[^\{\}\|]*?)(?<label>\|[^\}]*?)?\}\}/)) {
      suffix = match.groups.suffix;
      fullSuffix = match[0];
      label = match.groups.label || "";
    // There's no closing "}}" on this line, so just grab the rest of the word after the cursor instead.
    } else if (match = this.selectionSuffixLine.match(/^\S*/)) {
      suffix = match[0];
      fullSuffix = suffix;
    }

    return {
      type: "tag_query",
      term: `${prefix}${suffix}`.toLowerCase(),
      fullTerm: `${fullPrefix}${fullSuffix}`,
      prefix,
      fullPrefix,
      formatCompletion: word => `${lhs}${operator}${category}${word}${label}}}`
    };
  }

  // @returns {Object} - The autocompletion query for an :emoji: reference, or null if the cursor isn't inside one.
  getEmoji() {
    // Look for a ":" that's starting a new word, followed by the emoji name typed so far.
    // Example: "foo :smi" -> prefix is "smi"
    let match = this.selectionPrefixLine.match(/(?:[ \r\n/\\()[\]{}<>]|^):(?<prefix>[a-zA-Z0-9_]*)$/);
    if (!match) {
      return null;
    }

    let prefix = match.groups.prefix;
    let suffix = this.selectionSuffixLine.match(/^\S*/)[0];
    let fullPrefix = `:${prefix}`;

    return {
      type: "emoji",
      term: `${prefix}${suffix}`,
      fullTerm: `${fullPrefix}${suffix}`,
      prefix,
      fullPrefix,
      formatCompletion: word => word
    };
  }

  // @returns {Object} - The autocompletion query for an @mention, or null if the cursor isn't inside one.
  // See user_name_validator.rb for the username rules.
  getMention() {
    // Look for an "@" that's starting a new word, followed by the username typed so far.
    // Example: "hi @evaz" -> prefix is "evaz"
    let match = this.selectionPrefixLine.match(/(?:[^a-zA-Z0-9\[\{]|^)@(?<prefix>[a-zA-Z0-9_.\-\p{Script=Han}\p{Script=Hangul}\p{Script=Hiragana}\p{Script=Katakana}]+)$/u);
    if (!match) {
      return null;
    }

    let prefix = match.groups.prefix;
    let suffix = this.selectionSuffixLine.match(/^\S*/)[0];
    let fullPrefix = `@${prefix}`;

    return {
      type: "mention",
      term: `${prefix}${suffix}`,
      fullTerm: `${fullPrefix}${suffix}`,
      prefix,
      fullPrefix,
      formatCompletion: word => word
    };
  }

  // @return {Array} - The autocompletions for the currently typed word, or nothing if the word can't be autocompleted.
  async autocompletions() {
    let query = this.autocompletionQuery;

    if (query.type === "tag") {
      return await Autocomplete.autocompleteSource(query.term, "tag");
    } else if (query.type === "tag_query") {
      return await Autocomplete.autocompleteSource(query.term, "tag_query");
    } else if (query.type === "mention") {
      return await Autocomplete.autocompleteSource(query.term, "mention");
    } else if (query.type === "emoji") {
      return await Autocomplete.autocompleteSource(query.term, "emoji", { limit: 50, allowEmpty: true });
    } else {
      return [];
    }
  }

  // Insert the selected autocompletion at the current cursor position.
  insertAutocompletion(event, completion, item) {
    let query = this.autocompletionQuery;
    let properName = item.getAttribute("data-autocomplete-proper-name");
    let formattedCompletion = query.formatCompletion(completion, properName);
    let start = 0;
    let end = 0;

    // If the user typed capitals, keep what they typed to preserve their capitalization. Otherwise, replace the whole query.
    if (query.prefix.match(/[A-Z]/) && completion.startsWith(query.prefix.toLowerCase().replace(/ /g, "_"))) {
      start = this.selectionStart;
      end = start + (query.fullTerm.length - query.fullPrefix.length);
      formattedCompletion = formattedCompletion.substring(query.fullPrefix.length);
    } else {
      start = this.selectionStart - query.fullPrefix.length;
      end = start + query.fullTerm.length;
    }

    // Add a space after the completion. If there's already a space, move the cursor past it instead.
    formattedCompletion += " ";
    if (this.input.value[end] === " ") {
      end += 1;
    }

    this.insertText(formattedCompletion, start, end);
    event.preventDefault();
  }

  completeNoResults() {
    let query = this.autocompletionQuery;
    let start = this.selectionStart - query.fullPrefix.length;
    let end = start + query.fullTerm.length;
    let closingTag = {
      tag: "]]",
      tag_query: "}}",
    }[query.type];

    let textToInsert = "";
    if (closingTag && !query.fullTerm.endsWith(closingTag)) {
      textToInsert += closingTag;
    }

    let needsSpace = this.input.value[end] !== " ";
    if (needsSpace) {
      textToInsert += " ";
    }

    if (textToInsert) {
      this.insertText(textToInsert, end, end);
    }

    let cursorPosition = end + textToInsert.length + (needsSpace ? 0 : 1);
    this.setCursorPosition(cursorPosition);
  }

  // Position the autocompletion menu below the cursor, or below the whole input in inline mode.
  positionAutocompleteMenu() {
    let menu = this.autocomplete.menu.element.get(0);

    computePosition(this.inline ? this.input : this.queryRange, menu, {
      placement: "bottom-start",
      middleware: [
        inline(),
        autoPlacement({
          allowedPlacements: ["bottom-start", "top-start"],
        }),
        shift({
          boundary: $("#page").get(0),
        }),
      ]
    }).then(({ x, y }) => {
      menu.style.top = y + "px";
      menu.style.left = x + "px";
    });
  }

  // @returns {Range} The range of text that corresponds to the current autocompletion query.
  get queryRange() {
    let query = this.autocompletionQuery;
    let queryLength = query.prefix?.length || 0;
    let start = this.selectionStart - queryLength;
    let end = start + queryLength;

    return this.textRange(start, end);
  }

  // Get a range of text from the editor, used for computing the screen position of the selected text.
  //
  // @param {Number} start - The start position of the range (in characters from the start of the text).
  // @param {Number} end - The end position of the range (in characters from the start of the text).
  // @returns {Range} The range of text.
  textRange(start = this.selectionStart, end = this.selectionEnd) {
    this.mirror.scrollTop = this.input.scrollTop;
    this.mirrorRange.setStart(this.mirror.childNodes[0], start);
    this.mirrorRange.setEnd(this.mirror.childNodes[0], end);

    return this.mirrorRange;
  }

  // Render the preview HTML into `element` in preview mode, or clear it in edit mode.
  //
  // @param {HTMLElement} element - The element to render the preview into.
  async renderHtml(element) {
    if (this.previewMode) {
      let html = await this.fetchHtml();

      if (html !== null) {
        element.innerHTML = html;
      }
    } else {
      element.innerHTML = "";
    }
  }

  // Render the inline editor's preview HTML into `element`, scrolled to the same relative position as the input.
  // Also copy the input's line height, because Firefox doesn't let inputs have a line height below `normal`.
  //
  // @param {HTMLElement} element - The element to render the preview into.
  async renderInlineHtml(element) {
    let scrolled = this.input.scrollLeft / Math.max(1, this.input.scrollWidth - this.input.clientWidth);

    element.style.lineHeight = getComputedStyle(this.input).lineHeight;
    await this.renderHtml(element);
    element.scrollLeft = scrolled * (element.scrollWidth - element.clientWidth);
  }

  // @returns {String|null} The HTML representation of the DText input. If the request fails or times out, shows an
  // error notice, reverts to edit mode, and returns an empty string. Returns null if the request is aborted, either
  // by a newer request or by switching back to edit mode.
  async fetchHtml() {
    this.previewRequest?.abort();
    this.previewLoading = true;

    this.previewRequest = $.ajax({
      type: "POST",
      url: "/dtext_preview",
      data: {
        body: this.dtext,
        inline: this.inline,
        media_embeds: this.mediaEmbeds,
      },
      timeout: this.previewTimeout,
    });

    try {
      return await this.previewRequest;
    } catch (error) {
      if (error.statusText === "abort") {
        return null;
      }

      Notice.error("Failed to load preview");
      this.mode = "edit";
      return "";
    } finally {
      this.previewLoading = this.previewRequest.state() === "pending";
    }
  }
}

// The DText editor. Used as `x-data="dtextEditorComponent($root)"`.
Alpine.data("dtextEditorComponent", (root) => ({
  editor: new DTextEditor(root),
}));
