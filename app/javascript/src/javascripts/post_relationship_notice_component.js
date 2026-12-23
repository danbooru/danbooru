import Alpine from "@alpinejs/csp";
import Cookie from "./cookie";

// The parent and child post notices on the post page. Remembers whether the previews are hidden in a cookie.
Alpine.data("postRelationshipNotice", (open) => ({
  open,

  init() {
    this.scrollToCurrentPost();
  },

  toggle() {
    this.open = !this.open;

    if (this.open) {
      Cookie.put("show-relationship-previews", "1");
      this.$nextTick(() => this.scrollToCurrentPost());
    } else {
      Cookie.put("show-relationship-previews", "0");
    }
  },

  // Scroll the previews so that the current post is visible, along with half of the post before it.
  // Also called as each thumbnail loads, because thumbnails have no width until then.
  scrollToCurrentPost() {
    let post = this.$root.querySelector(".current-post");
    let previousPost = post?.previousElementSibling;

    if (!this.open || !previousPost) {
      return;
    }

    let container = post.parentElement;
    let offset = post.getBoundingClientRect().left - container.getBoundingClientRect().left;
    container.scrollLeft += offset - (previousPost.getBoundingClientRect().width / 2);
  },
}));
