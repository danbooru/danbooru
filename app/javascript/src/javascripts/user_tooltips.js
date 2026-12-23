import Tooltip from './tooltip';

export default class UserTooltip extends Tooltip {
  static NAME = "user-tooltip";
  static SELECTOR = "*:not(.user-tooltip-name) > a.user, a.dtext-user-id-link, a.dtext-user-mention-link";

  static options() {
    return { touch: false, maxWidth: 600 };
  }

  static url(reference) {
    if (reference.matches("a.dtext-user-mention-link")) {
      return `/users?${new URLSearchParams({ name: reference.dataset.userName, variant: "tooltip" })}`;
    }

    let id = reference.dataset.userId ?? /\/users\/(\d+)/.exec(reference.getAttribute("href"))[1];
    return `/users/${id}?variant=tooltip`;
  }
}

$(document).ready(() => UserTooltip.initialize());
