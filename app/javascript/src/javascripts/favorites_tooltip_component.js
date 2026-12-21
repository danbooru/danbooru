import Tooltip from "./tooltip";

export default class FavoritesTooltipComponent extends Tooltip {
  static NAME = "favorites-tooltip";
  static SELECTOR = "span.post-favcount a";
  static SHOW_DELAY = 125;
  static RELOAD = true;

  static url(reference) {
    return `/posts/${reference.closest("[data-id]").dataset.id}/favorites?variant=tooltip`;
  }
}

$(document).ready(() => FavoritesTooltipComponent.initialize());
