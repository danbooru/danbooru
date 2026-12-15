import Notice from "./notice";
import Utility, { isModifiedClick } from "./utility";

let FavoriteGroup = {};

FavoriteGroup.initialize_all = function() {
  if ($("#c-posts #a-show, #c-favorite-groups #a-new").length) {
    this.initialize_add_to_favgroup_dialog();
  }
}

FavoriteGroup.initialize_add_to_favgroup_dialog = function() {
  // The number keys add the post to the favorite group with that number. They're bound to the dialog, so they only work
  // while it's open, and don't compete with other page shortcuts like the video player's.
  $(document).on("keydown.danbooru", "#add-to-favgroup-dialog", "1 2 3 4 5 6 7 8 9 0", FavoriteGroup.add_post_by_number);
  $(document).on("click.danbooru", "#add-to-favgroup-dialog .add-to-favgroup, #a-new .add-to-favgroup", FavoriteGroup.add_post);
}

FavoriteGroup.add_post = function(e) {
  if (isModifiedClick(e)) {
    return;
  }

  e.preventDefault();
  let favgroup_id = $(e.currentTarget).data("favgroup-id");
  let post_id = $(e.currentTarget).data("post-id") || Utility.meta("post-id");
  $.ajax({ type: "PUT", url: `/favorite_groups/${favgroup_id}/add_post.js`, data: { post_id } }).done(script => $.globalEval(script, { nonce: Utility.meta("csp-nonce") }))
    .fail(() => Notice.error("Couldn't add the post to the favorite group. Try again."));
}

FavoriteGroup.add_post_by_number = function(e) {
  const number = e.shortcut === "0" ? 10 : e.shortcut;
  $(`#add-to-favgroup-${number}`).get(0)?.click();
  e.preventDefault();
}

$(function() {
  FavoriteGroup.initialize_all();
});

export default FavoriteGroup
