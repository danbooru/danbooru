import Dialog from './dialog'
import Utility from './utility'
import { isMobile, isModifiedClick } from './utility'
import Notice from './notice'
import escape from 'lodash/escape'
import Cookie from './cookie'
import Note from './notes'
import Swipeable from './swipeable'
import TagEditor from './tag_editor'

let Post = {};

Post.pending_update_count = 0;
Post.update_errors = []; // The HTML error messages for the posts that failed in the current batch of updates.
Post.MAX_UPDATE_ERRORS = 5;
Post.EDIT_DIALOG_WIDTH = 640;
Post.EDIT_DIALOG_MIN_HEIGHT = 320;

Post.initialize_all = function() {

  if ($("#c-posts").length) {
    this.initialize_saved_searches();
  }

  if ($("#c-posts").length && $("#a-index").length) {
    this.initialize_excerpt();
    this.initialize_post_preview_options_menu();
  }

  if ($("#c-posts #a-index, #c-posts #a-show").length) {
    Swipeable.navigateOnSwipe(document.body);
  }

  if ($("#c-posts").length && $("#a-show").length) {
    this.initialize_links();
    this.initialize_post_relationship_previews();
    this.initialize_post_sections();
    this.initialize_post_image_resize_links();
  }

  if ($("#c-posts #a-show, #c-uploads #a-show").length) {
    this.initialize_edit_dialog();
  }
}

Post.initialize_edit_dialog = function() {
  $("#open-edit-dialog").show().on("click.danbooru", function(e) {
    Post.open_edit_dialog();
    e.preventDefault();
  });
}

Post.open_edit_dialog = function() {
  if ($("#edit-dialog").length === 1) {
    return;
  }

  $(document).trigger("danbooru:open-post-edit-dialog");

  $("#edit").show();
  $("#comments").hide();
  $("#post-sections li").removeClass("active");
  $("#post-edit-link").parent("li").addClass("active");

  $(".upload-container").css("display", "block");
  $(".upload-container .docking-menu-tab").hide();

  let editor = TagEditor.find();

  var dialog = $("<div/>").attr("id", "edit-dialog");
  $("#form").appendTo(dialog);
  dialog.dialog({
    title: "Edit tags",
    width: Post.EDIT_DIALOG_WIDTH,
    height: Math.max($(window).height() * 0.50, Post.EDIT_DIALOG_MIN_HEIGHT),
    position: {
      my: "right top",
      at: "right-20 top+20",
      of: window
    },
    drag: function(e, ui) {
      editor.closeAutocomplete();
    },
    close: Post.close_edit_dialog
  });
  dialog.dialog("widget").draggable("option", "containment", "none");

  var pin_button = $("<button/>").button({ icon: "ui-icon-pin-w", label: "pin", showLabel: false });
  dialog.parent().find(".ui-dialog-titlebar-close").before(pin_button);
  pin_button.on("click.danbooru", function(e) {
    var dialog_widget = $('.ui-dialog:has(#edit-dialog)');
    var pos = dialog_widget.offset();

    if (dialog_widget.css("position") === "absolute") {
      pos.left -= $(window).scrollLeft();
      pos.top -= $(window).scrollTop();
      dialog_widget.offset(pos).css({ position: "fixed" });
      dialog.dialog("option", "resize", function() { dialog_widget.css({ position: "fixed" }); });

      pin_button.button("option", "icon", "ui-icon-pin-s");
    } else {
      pos.left += $(window).scrollLeft();
      pos.top += $(window).scrollTop();
      dialog_widget.offset(pos).css({ position: "absolute" });
      dialog.dialog("option", "resize", function() { /* do nothing */ });

      pin_button.button("option", "icon", "ui-icon-pin-w");
    }
  });

  dialog.parent().mouseout(function(e) {
    dialog.parent().css({"opacity": 0.6, "transition": "opacity .4s ease"});
  }).mouseover(function(e) {
    dialog.parent().css({"opacity": 1, "transition": "opacity .2s ease"});
  });

  editor.focus();
}

Post.close_edit_dialog = function(e, ui) {
  $("#form").appendTo($("#c-posts #edit, .upload-edit-container"));
  $(".upload-container").css("display", "");
  $(".upload-container .docking-menu-tab").show();
  $("#edit-dialog").remove();
  $(document).trigger("danbooru:close-post-edit-dialog");
}

Post.initialize_links = function() {
  $("#copy-notes").on("click.danbooru", function(e) {
    var current_post_id = $("meta[name=post-id]").attr("content");
    var other_post_id = parseInt(prompt("Enter the ID of the post to copy all notes to:"), 10);

    if (!Number.isNaN(other_post_id)) {
      $.ajax("/posts/" + current_post_id + "/copy_notes", {
        type: "PUT",
        data: {
          other_post_id: other_post_id
        },
        success: function(data) {
          Notice.info("Successfully copied notes to <a href='" + other_post_id + "'>post #" + other_post_id + "</a>");
        },
        error: function(data) {
          if (data.status === 404) {
            Notice.error("Error: Invalid destination post");
          } else if (data.responseJSON && data.responseJSON.reason) {
            Notice.error("Error: " + escape(data.responseJSON.reason));
          } else {
            Notice.error("There was an error copying notes to <a href='" + other_post_id + "'>post #" + other_post_id + "</a>");
          }
        }
      });
    }

    e.preventDefault();
  });
}

Post.initialize_post_relationship_previews = function() {
  var current_post_id = $("meta[name=post-id]").attr("content");
  var $current_post = $(`[id=post_${current_post_id}]`);
  $current_post.addClass("current-post");
  Post.scroll_relationship_preview($current_post);

  if (Cookie.get("show-relationship-previews") === "0") {
    this.toggle_relationship_preview($("#has-children-relationship-preview"), $("#has-children-relationship-preview-link"));
    this.toggle_relationship_preview($("#has-parent-relationship-preview"), $("#has-parent-relationship-preview-link"));
  }

  $("#has-children-relationship-preview-link").on("click.danbooru", function(e) {
    Post.toggle_relationship_preview($("#has-children-relationship-preview"), $(this));
    e.preventDefault();
  });

  $("#has-parent-relationship-preview-link").on("click.danbooru", function(e) {
    Post.toggle_relationship_preview($("#has-parent-relationship-preview"), $(this));
    e.preventDefault();
  });
}

Post.toggle_relationship_preview = function(preview, preview_link) {
  preview.toggle();
  if (preview.is(":visible")) {
    preview_link.html("&laquo; hide");
    Cookie.put("show-relationship-previews", "1");
    Post.scroll_relationship_preview(preview.find(".current-post"));
  } else {
    preview_link.html("show &raquo;");
    Cookie.put("show-relationship-previews", "0");
  }
}

Post.scroll_relationship_preview = function($post) {
  let $post_container = $post.parent('.posts-container');
  let $previous_post = $post.prev();

  if ($post.length === 0 || $post_container.length === 0 || $previous_post.length === 0) {
    return;
  }

  let post = $post.get(0);
  let post_container = $post_container.get(0);
  let previous_post = $previous_post.get(0);
  let post_rect = post.getBoundingClientRect();
  let post_container_rect = post_container.getBoundingClientRect();
  let previous_post_rect = previous_post.getBoundingClientRect();
  let target_scroll_left = post_container.scrollLeft + (post_rect.left - post_container_rect.left) - (previous_post_rect.width / 2);
  let max_scroll_left = Math.max(0, post_container.scrollWidth - post_container.clientWidth);

  post_container.scrollLeft = Math.max(0, Math.min(target_scroll_left, max_scroll_left));
}

Post.initialize_post_preview_options_menu = function() {
  $(document).on("click.danbooru", "a.post-preview-show-votes", (e) => {
    if (isModifiedClick(e)) {
      return;
    }

    Post.set_show_votes(true);
    e.preventDefault();
  });

  $(document).on("click.danbooru", "a.post-preview-hide-votes", (e) => {
    if (isModifiedClick(e)) {
      return;
    }

    Post.set_show_votes(false);
    e.preventDefault();
  });
}

// Save whether to show scores under thumbnails, then reload the page.
//
// @param {Boolean} show_votes - True to show scores.
Post.set_show_votes = function(show_votes) {
  Cookie.put("post_preview_show_votes", show_votes);

  // Remove the URL param, because it overrides the cookie.
  let url = new URL(location.href);
  url.searchParams.delete("show_votes");
  history.replaceState(null, "", url);
  location.reload();
}

Post.view_original = function(e = null) {
  if (isMobile() || isModifiedClick(e)) {
    // Do the default behavior (navigate to image)
    return;
  }

  var $image = $("#image");
  var $post = $(".image-container");
  $image.attr("src", $(".image-view-original-link").attr("href"));
  $image.css("filter", "blur(8px)");
  $image.width($post.data("width"));
  $image.height($post.data("height"));
  $image.on("load.danbooru", function() {
    $image.css("animation", "sharpen 0.5s forwards");
  });
  Note.Box.scale_all();
  $("body").attr("data-post-current-image-size", "original");
  e?.preventDefault();
}

Post.view_large = function(e = null) {
  if (isMobile() || isModifiedClick(e)) {
    // Do the default behavior (navigate to image)
    return;
  }

  var $image = $("#image");
  var $post = $(".image-container");
  $image.attr("src", $(".image-view-large-link").attr("href"));
  $image.css("filter", "blur(8px)");
  $image.width($post.data("large-width"));
  $image.height($post.data("large-height"));
  $image.on("load.danbooru", function() {
    $image.css("animation", "sharpen 0.5s forwards");
  });
  Note.Box.scale_all();
  $("body").attr("data-post-current-image-size", "large");
  e?.preventDefault();
}

Post.toggle_fit_window = function(e) {
  $("#image").toggleClass("fit-width");
  Note.Box.scale_all();
  e.preventDefault();
};

Post.initialize_post_image_resize_links = function() {
  $(document).on("click.danbooru", ".image-view-original-link", Post.view_original);
  $(document).on("click.danbooru", ".image-view-large-link", Post.view_large);
  $(document).on("click.danbooru", ".image-resize-to-window-link", Post.toggle_fit_window);

  if ($("#image-resize-notice").length) {
    Utility.keydown("v", "resize", function(e) {
      if ($("body").attr("data-post-current-image-size") === "large") {
        Post.view_original();
      } else {
        Post.view_large();
      }
    });
  }
}

Post.initialize_excerpt = function() {
  $("#excerpt").hide();

  $("#show-posts-link").on("click.danbooru", function(e) {
    $("#show-posts-link").addClass("active");
    $("#show-excerpt-link").removeClass("active");
    $("#posts").show();
    $("#excerpt").hide();
    e.preventDefault();
  });

  $("#show-excerpt-link").on("click.danbooru", function(e) {
    if ($(this).hasClass("active") || isModifiedClick(e)) {
      return;
    }
    $("#show-posts-link").removeClass("active");
    $("#show-excerpt-link").addClass("active");
    $("#posts").hide();
    $("#excerpt").show();
    e.preventDefault();
  });

  if (!$(".post-preview").length && /No posts found/.test($("#posts").html())) {
    $("#show-excerpt-link").click();
  }
}

Post.initialize_post_sections = function() {
  $("#post-sections li a,#side-edit-link").on("click.danbooru", function(e) {
    if (e.target.hash === "#comments") {
      $("#comments").show();
      $("#edit").hide();
    } else if (e.target.hash === "#edit") {
      $("#edit").show();
      $("#comments").hide();
      TagEditor.find().focus();
      $(document).trigger("danbooru:open-post-edit-tab");
    } else {
      $("#edit").hide();
      $("#comments").hide();
    }

    $("#post-sections li").removeClass("active");
    $(e.target).parent("li").addClass("active");
    e.preventDefault();
  });
}

Post.show_pending_update_notice = function() {
  if (Post.update_errors.length > 0) {
    // Keep showing the errors until the next batch of updates.
    let hidden_count = Post.update_errors.length - Post.MAX_UPDATE_ERRORS;
    let errors = Post.update_errors.slice(0, Post.MAX_UPDATE_ERRORS);
    if (hidden_count > 0) {
      errors.push(`and ${hidden_count} more`);
    }
    Notice.error(errors.join("<br>"));
  } else if (Post.pending_update_count === 0) {
    Notice.info("Posts updated");
  } else {
    Notice.info(`Updating posts (${Post.pending_update_count} pending)...`);
  }
}

Post.tag = function(post_id, tags) {
  tags ??= "";
  const tag_string = (Array.isArray(tags) ? tags.join(" ") : String(tags));
  Post.update(post_id, "tag-script", { post: { old_tag_string: "", tag_string: tag_string }});
}

// Favorite or unfavorite a post. This uses the favorites endpoint instead of a `fav:me` tag edit, so it doesn't create a
// post version or add automatic tags.
Post.favorite = async function(post_id, favorite) {
  try {
    let request = favorite ? { type: "POST", url: "/favorites.js", data: { post_id } } : { type: "DELETE", url: `/favorites/${post_id}.js` };
    let script = await $.ajax(request);
    $.globalEval(script, { nonce: Utility.meta("csp-nonce") });
  } catch (err) {
    Notice.error(`Couldn't ${favorite ? "favorite" : "unfavorite"} post #${post_id}`);
  }
}

Post.update = async function(post_id, mode, params) {
  if (Post.pending_update_count === 0) {
    Post.update_errors = [];
  }

  try {
    Post.pending_update_count += 1;
    Post.show_pending_update_notice()

    let urlParams = new URLSearchParams(window.location.search);
    let show_votes = urlParams.get("show_votes");
    let size = urlParams.get("size");

    let script = await $.ajax({ type: "PUT", url: `/posts/${post_id}.js`, data: { mode, show_votes, size, ...params }});
    $.globalEval(script, { nonce: Utility.meta("csp-nonce") });
  } catch (err) {
    let reason = { 403: " (access denied)", 429: " (too many requests)" }[err.status] ?? "";
    Post.update_errors.push(`Couldn't update post #${post_id}${reason}`);
  } finally {
    Post.pending_update_count -= 1;
    Post.show_pending_update_notice();
  }
}

Post.initialize_saved_searches = function() {
  $("#save-search").on("click.danbooru", function(e) {
    let url = $(this).data("edit-url");
    if (!url) {
      const params = new URLSearchParams({ "saved_search[query]": $("#tags").val() });
      url = `/saved_searches/new?${params}`;
    }
    Dialog.load(url, { name: "save search" });

    e.preventDefault();
  });
}

$(document).ready(function() {
  Post.initialize_all();
});

export default Post
