import Notice from "./notice";
import TagEditor from "./tag_editor";
import Utility from "./utility";

class SourceDataComponent {
  static initialize() {
    $(document).on("click.danbooru", ".source-data-fetch", SourceDataComponent.fetchData);
  }

  static async fetchData(e) {
    let url = $("#post_source").val();

    e.preventDefault();

    if (/^https?:\/\//.test(url)) {
      $(".source-data").addClass("loading");

      try {
        let script = await $.get("/source.js", {
          url: url,
          upload_media_asset_id: $("#upload_media_asset_id").val(), // only on the upload page
          post_id: Utility.meta("post-id"), // only on the post page
        });
        $.globalEval(script, { nonce: Utility.meta("csp-nonce") });
        $(document).trigger("danbooru:related-tags-updated");

        // The source data is above the tag box, so loading it can push the tag box off the screen.
        let editor = TagEditor.find();
        if (editor.focused) {
          editor.scrollIntoView();
        }
      } catch (error) {
        Notice.error(`Error fetching source data (error: ${error.status} ${error.statusText})`);
      } finally {
        $(".source-data").removeClass("loading");
      }
    }
  }
}

$(document).ready(SourceDataComponent.initialize);

export default SourceDataComponent;
