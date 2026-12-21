import Tooltip from "./tooltip";

export default class PostVotesTooltipComponent extends Tooltip {
  // Trigger on the post score link; see PostVotesComponent.
  static NAME = "post-votes-tooltip";
  static SELECTOR = "span.post-votes span.post-score > a";
  static SHOW_DELAY = 375;
  static RELOAD = true;

  static url(reference) {
    return `/post_votes?search[post_id]=${reference.closest("[data-id]").dataset.id}&variant=tooltip`;
  }
}

$(document).ready(() => PostVotesTooltipComponent.initialize());
