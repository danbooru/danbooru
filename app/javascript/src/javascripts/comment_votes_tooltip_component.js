import Tooltip from "./tooltip";

export default class CommentVotesTooltipComponent extends Tooltip {
  // Trigger on the comment score link; see CommentComponent.
  static NAME = "comment-tooltip";
  static SELECTOR = "span.comment-score";
  static SHOW_DELAY = 125;
  static RELOAD = true;

  static url(reference) {
    return `/comments/${reference.closest("[data-id]").dataset.id}/votes?variant=tooltip`;
  }
}

$(document).ready(() => CommentVotesTooltipComponent.initialize());
