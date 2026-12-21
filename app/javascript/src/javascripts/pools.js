import Notice from "./notice";

// The forms for ordering the posts in a pool or favorite group.
$(document).on("ajax:error", "#ordering-form", () => Notice.error("Couldn't save the order. Try again."));
