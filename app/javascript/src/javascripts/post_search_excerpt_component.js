import Alpine from "@alpinejs/csp";
import { isModifiedClick } from "./utility";

// The tabs on the post index page for switching between the posts and the artist, wiki, pool, or favgroup excerpt.
Alpine.data("postSearchExcerpt", (open) => ({
  open,

  // Clicking the tab again when the excerpt is already open follows the link to the full page.
  showExcerpt(event) {
    if (this.open || isModifiedClick(event)) {
      return;
    }

    event.preventDefault();
    this.open = true;
  },
}));
