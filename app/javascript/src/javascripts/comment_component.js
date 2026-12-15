import { isModifiedClick } from "./utility";

class CommentComponent {
  static initialize() {
    if ($("#c-posts #a-show, #c-comments").length) {
      $(document).on("click.danbooru.comment", ".expand-comment-response", CommentComponent.showNewCommentForm);
      $(document).on("click.danbooru.comment", ".edit_comment button[name=cancel]", CommentComponent.hideCommentForm);
    }
  }

  static showNewCommentForm(e) {
    if (isModifiedClick(e)) {
      return;
    }

    $(e.target).hide();
    var $form = $(e.target).closest("div.new-comment").find("form");
    $form.show();
    $form[0].scrollIntoView(false);
    $form.find("textarea").selectEnd();
    e.preventDefault();
  }

  static hideCommentForm(e) {
    let $form = $(e.target).closest("form");
    $form.hide();
    $form.closest("div.new-comment").find(".expand-comment-response").show();
  }
}

$(document).ready(CommentComponent.initialize);

export default CommentComponent;
