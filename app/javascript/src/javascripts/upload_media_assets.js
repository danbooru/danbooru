import Notice from "./notice";
import Utility, { poll } from "./utility";

export default class UploadMediaAsset {
  static async loadAssets() {
    while ($(".upload-media-asset-loading").length) {
      let ids = $(".upload-media-asset-loading").map((i, el) => $(el).attr("data-id")).toArray().join(",");
      let size = $(".upload-media-asset-gallery").attr("data-size");

      try {
        let script = await poll(
          () => $.get("/upload_media_assets.js", { search: { status: "active failed", id: ids }, size: size }),
          "Couldn't check if the files finished uploading. Reload the page to try again."
        );
        $.globalEval(script, { nonce: Utility.meta("csp-nonce") });
        await new Promise(resolve => $(() => resolve())); // The script updates the page in a `$(...)` callback.
      } catch (error) {
        Notice.error(error.message);
        return;
      }
    }
  }
}

$(function() {
  UploadMediaAsset.loadAssets();
});
