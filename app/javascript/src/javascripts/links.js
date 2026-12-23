import { isModifiedClick } from "./utility";

let Links = {};

Links.initializeAll = function() {
  Links.initializeLinks("comment");
  Links.initializeLinks("forum_post");
}

Links.initializeLinks = function(type) {
  const re = new RegExp(`${type}s/(\\d+)$`);

  // Skip links that do something to the comment or forum post, like Delete, instead of linking to it.
  $(`a[href^='/${type}s/']:not([data-remote], [data-method])`).on("click.danbooru", function(e) {
    if (isModifiedClick(e)) {
      return;
    }

    // Use the link itself, not `e.target`, which may be an icon inside the link.
    const id = this.href.match(re)?.[1];
    const ref = `#${type}_${id}`;
    const el = $(ref);

    if (el.length) {
      e.preventDefault();
      // This doesn't update the selection properly.
      // history.replaceState(undefined, undefined, ref);
      location.hash = ref;
    }
  });
}

$(Links.initializeAll);

export default Links;
