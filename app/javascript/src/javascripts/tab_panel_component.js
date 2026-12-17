import Alpine from "@alpinejs/csp";
import { isModifiedClick } from "./utility";

// A set of tabs. If `updateUrl` is true, clicking a tab puts the tab's link in the URL (e.g. /settings?tab=advanced),
// so that tabs can be linked to.
Alpine.data("tabPanel", (active, updateUrl) => ({
  active,

  show(event, index) {
    if (updateUrl && isModifiedClick(event)) {
      return;
    }

    event.preventDefault();
    this.active = index;

    if (updateUrl) {
      window.history.replaceState(window.history.state, "", event.currentTarget.href);
    }
  },
}));
