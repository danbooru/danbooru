import Notice from './notice';
import { errorFromResponse } from './utility';
import escape from 'lodash/escape';

let PostVersion = {};

PostVersion.initialize_all = function() {
  if ($("#c-post-versions #a-index").length) {
    PostVersion.initialize_undo();
  }
};

PostVersion.initialize_undo = function() {
  /* Expand the clickable area of the checkbox to the entire table cell. */
  $(".post-version-select-column").on("click.danbooru", function(event) {
    $(event.target).find(".post-version-select-checkbox:not(:disabled)").prop("checked", (_, checked) => !checked).change();
  });

  $("#post-version-select-all-checkbox").on("change.danbooru", function(event) {
    $("td .post-version-select-checkbox:not(:disabled)").prop("checked", $("#post-version-select-all-checkbox").prop("checked")).change();
  });

  $(".post-version-select-checkbox").on("change.danbooru", function(event) {
    let checked = $("td .post-version-select-checkbox:checked");
    $("#subnav-undo-selected").text(`Undo selected (${checked.length})`);
    $(".post-version-undo-selected-links").toggleClass("hidden", checked.length === 0);
  });

  $("#subnav-undo-selected").on("click.danbooru", PostVersion.undo_selected);
};

PostVersion.undo_selected = async function () {
  event.preventDefault();

  let updated = 0;
  let selected_rows = $("td .post-version-select-checkbox:checked").parents("tr");

  for (let row of selected_rows) {
    let id = $(row).data("id");

    try {
      await $.ajax(`/post_versions/${id}/undo.json`, { method: "PUT" });
    } catch (xhr) {
      let response = xhr.responseJSON ?? {};
      let message = response.message || errorFromResponse(response) || "Couldn't undo the next change.";
      Notice.error(`${updated}/${selected_rows.length} changes undone. Error: ${escape(message)}`);
      return;
    }

    updated++;
    Notice.info(`${updated}/${selected_rows.length} changes undone.`);
  }
};

$(document).ready(PostVersion.initialize_all);
export default PostVersion;
