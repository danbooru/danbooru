import SourceDataComponent from "./source_data_component.js";
import TagEditor from "./tag_editor.js";
import Utility, { isModifiedClick } from './utility';
import Notice from './notice';
import Alpine from '@alpinejs/csp';

Alpine.store("relatedTags", {
  loading: false,
});

let RelatedTag = {};

RelatedTag.MAX_RELATED_TAGS = 25;
RelatedTag.loaded_tag = null; // The tag the related tags were last loaded for.

RelatedTag.initialize_all = function() {
  $(document).on("change.danbooru", ".related-tags input", RelatedTag.toggle_tag);
  $(document).on("click.danbooru", ".related-tags .tag-list a", RelatedTag.toggle_tag);
  $(document).on("input.danbooru.relatedTags", ".tag-editor textarea", RelatedTag.update_selected);
  $(document).on("click.danbooru.relatedTags", ".tag-editor textarea", RelatedTag.update_current_tag);

  $(document).on("danbooru:open-post-edit-dialog", RelatedTag.show);

  // Initialize the recent/favorite/translated/artist tag columns once, the first time the related tags are shown.
  $(document).one("danbooru:show-related-tags", RelatedTag.initialize_recent_and_favorite_tags);
  $(document).one("danbooru:show-related-tags", SourceDataComponent.fetchData);

  // Show the related tags automatically when the "Edit" tab is opened, or by default on the uploads page.
  $(document).on("danbooru:open-post-edit-tab", RelatedTag.show);
  if ($("#c-uploads #a-show #p-single-asset-upload").length) {
    RelatedTag.show();
  }
}

RelatedTag.initialize_recent_and_favorite_tags = function(event) {
  let media_asset_id = $("#related-tags-container").attr("data-media-asset-id");
  $.get("/related_tag.js", { user_tags: true, media_asset_id: media_asset_id }).done(script => {
    $.globalEval(script, { nonce: Utility.meta("csp-nonce") });
    $(document).trigger("danbooru:related-tags-updated"); // Let ColoredTagInput harvest the newly loaded tags.
  }).fail(xhr => {
    // The status is 0 when the request is aborted by leaving the page.
    if (xhr.status !== 0) {
      Notice.error("Couldn't load your recent and frequent tags.");
    }
  });
}

RelatedTag.update_related_tags = async function(event) {
  if (event.button === 0 && !isModifiedClick(event)) {
    event.preventDefault();
    Alpine.store("relatedTags").loading = true;
    let query = TagEditor.find().currentTag;

    try {
      let script = await $.get("/related_tag.js", { query, limit: RelatedTag.MAX_RELATED_TAGS });
      $.globalEval(script, { nonce: Utility.meta("csp-nonce") });
      RelatedTag.loaded_tag = query;
      $(document).trigger("danbooru:related-tags-updated"); // Let ColoredTagInput harvest the newly loaded tags.
      RelatedTag.show();
    } catch (_error) {
      Notice.error("Error loading the related tags.");
    } finally {
      Alpine.store("relatedTags").loading = false;
    }
  }
}

RelatedTag.update_current_tag = function() {
  let current_tag = TagEditor.find().currentTag;

  if (current_tag) {
    $(".general-related-tags-column").removeClass("hidden");
    $(".related-tags-current-tag").show().text(current_tag.replace(/_/g, " "));
    $(".related-tags-current-tag").attr("href", `/posts?tags=${encodeURIComponent(current_tag)}`);
  }
}

RelatedTag.update_selected = function(e) {
  let current_tags = TagEditor.find().tagNames;

  $(".related-tags li").each((_, li) => {
    let tag_name = $(li).find("a").attr("data-tag-name");

    if (current_tags.includes(tag_name)) {
      $(li).addClass("selected");
      $(li).find("input").prop("checked", true);
    } else {
      $(li).removeClass("selected");
      $(li).find("input").prop("checked", false);
    }
  });

  RelatedTag.update_current_tag();
}

RelatedTag.toggle_tag = function(e) {
  if (isModifiedClick(e)) {
    return;
  }

  let tag = $(e.target).closest("li").find("a").attr("data-tag-name");
  TagEditor.find().toggleTag(tag);
  RelatedTag.update_selected();
  e.preventDefault();
}

RelatedTag.show = function(e) {
  $(document).trigger("danbooru:show-related-tags");
  e?.preventDefault();
}

// The general related tags column. Clicking the header expands or collapses it, and loads the related tags for the
// current tag when it's expanded, unless they're already loaded.
Alpine.data("relatedTagsColumn", (collapsed) => ({
  collapsed,

  toggle(event) {
    this.collapsed = !this.collapsed;

    if (!this.collapsed && TagEditor.find().currentTag !== RelatedTag.loaded_tag) {
      RelatedTag.update_related_tags(event);
    }
  },

  update(event) {
    RelatedTag.update_related_tags(event);
  },
}));

$(function() {
  RelatedTag.initialize_all();
});

export default RelatedTag
