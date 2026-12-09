import Utility from "./utility";

let FavoriteGroup = {};

FavoriteGroup.initialize_all = function() {
  if ($("#c-posts").length && $("#a-show").length) {
    this.initialize_add_to_favgroup_dialog();
  }
}

FavoriteGroup.initialize_add_to_favgroup_dialog = function() {
  $("#add-to-favgroup-dialog").dialog({
    autoOpen: false,
    width: 700,
    modal: true,
  });

  // The number keys add the post to the favorite group with that number. They're bound to the dialog, so they only work
  // while it's open, and don't compete with other page shortcuts like the video player's.
  $("#add-to-favgroup-dialog").dialog("widget").on("keydown.danbooru", null, "1 2 3 4 5 6 7 8 9 0", FavoriteGroup.add_post_by_number);

  $("#open-favgroup-dialog-link").on("click.danbooru", FavoriteGroup.open_favgroup_dialog);
  $("#add-to-favgroup-dialog .add-to-favgroup").on("click.danbooru", FavoriteGroup.add_post);
}

FavoriteGroup.add_post = function(e) {
  if (e.ctrlKey || e.metaKey || e.shiftKey) {
    return;
  }

  e.preventDefault();
  let favgroup_id = $(e.currentTarget).data("favgroup-id");
  $.ajax({ type: "PUT", url: `/favorite_groups/${favgroup_id}/add_post.js`, data: { post_id: Utility.meta("post-id") } }).done(script => $.globalEval(script, { nonce: Utility.meta("csp-nonce") }));
}

FavoriteGroup.add_post_by_number = function(e) {
  const number = e.shortcut === "0" ? 10 : e.shortcut;
  $(`#add-to-favgroup-${number}`).get(0)?.click();
  e.preventDefault();
}

FavoriteGroup.open_favgroup_dialog = function(e) {
  $("#add-to-favgroup-dialog").dialog("open");
  e.preventDefault();
}

$(function() {
  FavoriteGroup.initialize_all();
});

export default FavoriteGroup
