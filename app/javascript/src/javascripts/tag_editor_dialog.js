import Dialog from "./dialog";
import TagEditor from "./tag_editor";

// The dialog for editing a post's tags on the post and upload pages. The page's edit form is moved into the dialog while
// it's open, and back to where it was when it's closed. See TagEditorDialogComponent.
export default class TagEditorDialog extends Dialog {
  static initialize() {
    const $element = $(".tag-editor-dialog");

    if ($element.length) {
      const dialog = new TagEditorDialog($element);

      $("#open-edit-dialog").on("click.danbooru", event => {
        dialog.open();
        event.preventDefault();
      });
    }
  }

  // @param element [Element, jQuery, String] The `<dialog>` rendered by TagEditorDialogComponent, or a selector for it.
  constructor(element) {
    super(element);

    this.$form = $("#form");
    this.$formContainer = this.$form.parent();

    this.$dialog.on("mouseenter.danbooru", () => this.$dialog.removeClass("dialog-faded"));
    this.$dialog.on("mouseleave.danbooru", () => this.$dialog.addClass("dialog-faded"));
    this.$dialog.on("close.danbooru", () => {
      if (!this.dialog.open) {
        this.moveForm(this.$formContainer);
        $(document).trigger("danbooru:close-post-edit-dialog");
      }
    });
  }

  open() {
    if (!this.dialog.open) {
      $(document).trigger("danbooru:open-post-edit-dialog");
      this.moveForm(this.$dialog.find(".dialog-content"));
    }

    this.$dialog.removeClass("dialog-faded");
    super.open();
    TagEditor.find(this.dialog).focus();
  }

  moveForm($container) {
    this.$form.appendTo($container);

    // Setting `appendTo` makes autocomplete look for the closest dialog again, so its menu moves with the form.
    this.$form.find(".tag-editor .ui-autocomplete-input").autocomplete("option", "appendTo", null);
  }
}

$(document).ready(TagEditorDialog.initialize);
