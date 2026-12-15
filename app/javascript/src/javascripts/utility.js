import { delegate } from 'tippy.js';
import Notice from './notice';
import capitalize from "lodash/capitalize";
import escape from "lodash/escape";
import Alpine from '@alpinejs/csp';

let Utility = {};

export function clamp(value, low, high) {
  return Math.max(low, Math.min(value, high));
}

export function delay(milliseconds) {
  return new Promise(resolve => setTimeout(resolve, milliseconds));
}

export function round(value, precision) {
  return Math.round(value / precision) * precision;
}

// Use this in click handlers on links, to let the browser handle clicks that open the link in a new tab or window.
//
// @param {MouseEvent|jQuery.Event|null} event - The click event, or null if the handler wasn't called by a click.
// @returns {Boolean} True if ctrl, cmd, alt, or shift was held during the click.
export function isModifiedClick(event) {
  return Boolean(event?.ctrlKey || event?.metaKey || event?.altKey || event?.shiftKey);
}

Utility.meta = function(key) {
  return $("meta[name=" + key + "]").attr("content");
}

// @param {HTMLInputElement|HTMLTextAreaElement} input - A text field.
// @returns {Array<String>} The parts of the word the caret is in, before and after the caret (e.g. ["hatsu", "ne_miku"]
//   for "1girl hatsu|ne_miku" with the caret at |).
export function wordAtCaret(input) {
  let caret = input.selectionStart;
  // Require `^` or `\s` before `\S*$` so long non-whitespace runs don't backtrack quadratically.
  return [input.value.substring(0, caret).match(/(?:^|\s)(\S*)$/)[1], input.value.substring(caret).match(/^\S*/)[0]];
}

export function isTouchscreen() {
  return window.matchMedia("(pointer: coarse)").matches;
}

export function isMobile() {
  return window.matchMedia("(max-width: 660px)").matches;
}

// The following function returns true if beforeinput, and thus getTargetRanges, is supported.
//
// https://developer.mozilla.org/en-US/docs/Web/API/Element/beforeinput_event#feature_detection
export function isBeforeInputEventAvailable() {
  return (
    window.InputEvent &&
    typeof InputEvent.prototype.getTargetRanges === "function"
  );
}

Utility.keydown = function(keys, namespace, handler, selector = document) {
  $(selector).on("keydown.danbooru." + namespace, null, keys, handler);
};

// @returns {Boolean} True if the emoji or reaction name matches the search term in an emoji picker. Punctuation
//   in the search term is ignored, so `:smile:` matches `smile`.
export function emojiMatches(name, search) {
  return name.toLowerCase().includes(search.toLowerCase().replace(/[^a-zA-Z0-9]/g, ''));
}

export function splitWords(string) {
  return string?.match(/\S+/g) || [];
}

export async function copyToClipboard(text, message = "Copied!") {
  try {
    await navigator.clipboard.writeText(text);
    Notice.info(message);
  } catch (error) {
    Notice.error("Couldn't copy to clipboard");
  }
}

// Copy a link's URL when it's clicked. Let the browser handle ctrl+clicks and other modified clicks.
//
// @param {MouseEvent} event - The click event on the link.
// @param {String} [message] - The notice to show after the link is copied.
export function copyLink(event, message) {
  if (isModifiedClick(event)) {
    return;
  }

  event.preventDefault();
  copyToClipboard(event.currentTarget.href, message);
}

export function printPage(url) {
  let iframe = document.createElement("iframe");
  iframe.style.display = "none";
  iframe.src = url;
  iframe.onload = () => iframe.contentWindow.print();
  document.body.appendChild(iframe);
}

export function createTooltip(name, options = {}) {
  return delegate("body", {
    allowHTML: true,
    interactive: true,
    maxWidth: "none",
    theme: `common-tooltip ${name}`,
    appendTo: document.querySelector("#tooltips"),
    popperOptions: {
      modifiers: [
        {
          name: "eventListeners",
          enabled: false,
        },
      ],
    },
    ...options
  });
}

// How long to wait between checks of an upload's status, in milliseconds.
Utility.upload_poll_delay = 250;

// Wait a moment, then send a request. If it fails, try again a few times, waiting longer after each failure.
//
// @param {Function} request - A function that sends the request and returns a promise.
// @param {String} errorMessage - The message of the error to throw if the request keeps failing. May contain HTML.
// @returns {Object} - The response.
export async function poll(request, errorMessage) {
  for (let failures = 0; failures < 5; failures++) {
    await delay(Utility.upload_poll_delay * (2 ** failures));

    try {
      return await request();
    } catch (err) {
      // Try again.
    }
  }

  throw new Error(errorMessage);
}

// Wait a moment, then get the upload's current status. Throws an error with an HTML message if it keeps failing.
//
// @param {Number} id - The ID of the upload.
// @returns {Object} - The upload object.
export async function pollUpload(id) {
  return poll(
    () => $.get(`/uploads/${id}.json`),
    `Couldn't check if the upload finished. Go to <a href="/uploads/${id}" target="_blank">upload #${id}</a> to see it.`
  );
}

// Upload a list of files or a URL to the site.
export async function uploadFilesOrURL(filesOrURL) {
  if (typeof filesOrURL === "string") {
    return uploadURL(filesOrURL);
  } else {
    return uploadFiles(filesOrURL);
  }
}

// Upload a list of files to the site.
// @param {File[]} files - The list of files to upload.
export async function uploadFiles(files) {
  let params = Object.fromEntries(Array.from(files).map((file, n) => [`upload[files][${n}]`, file]));

  return createUpload(params);
}

// Upload a URL to the site.
// @param {String} url - The URL to upload.
export async function uploadURL(url) {
  if (url.match(/^https?:\/\//)) {
    return createUpload({ "upload[source]": url });
  } else {
    throw new Error(`Invalid URL`);
  }
}

// Upload a list of files or a URL to the site. Throws an error if the upload fails.
//
// @param {Object} params - The parameters to pass to the upload endpoint.
// @returns {Object} - The upload object containing the upload status and the list of uploaded media assets.
export async function createUpload(params) {
  let formData = new FormData();

  for (let [key, value] of Object.entries(params)) {
    formData.append(key, value);
  }

  let response = await fetch("/uploads.json", {
    method: "POST",
    headers: { "X-CSRF-Token": document.querySelector("meta[name='csrf-token']")?.content },
    body: formData
  }).catch(() => {
    throw new Error("Upload failed. Try again."); // The server couldn't be reached.
  });

  let upload = await response.json().catch(() => ({})); // The response may be an HTML error page.
  if (!upload.id) {
    throw new Error(uploadError(upload) || "Upload failed. Try again.");
  }

  while (upload.status !== "completed" && !uploadError(upload)) {
    upload = await pollUpload(upload.id);
  }

  let error = uploadError(upload);
  if (error) {
    throw new Error(error);
  }

  return upload;
}

// Return the error message for a failed upload, HTML-escaped because it may contain the user's source URL or text
// from the source site, and it's shown as HTML by Notice.
export function uploadError(upload) {
  // The upload failed during processing (normally because the URL didn't contain any images)
  if (upload.status === "error") {
    let sourceCodeUrl = $("#source-code-link").attr("href");

    if (upload.error.includes("is not a supported site") && sourceCodeUrl) {
      return `${escape(upload.error)}, or open an issue on <a href="${escape(sourceCodeUrl)}/issues/new" target="_blank" rel="noopener noreferrer">GitHub</a> to request support for this site`;
    }

    return escape(upload.error);
  // The upload failed with a 4xx or 5xx error (normally rate limiting)
  } else if (upload.success === false && upload.message) {
    return escape(upload.message);
  // The upload failed with a validation error (normally an invalid URL or too many queued assets)
  } else if (upload.errors) {
    return escape(errorFromResponse(upload));
  } else if (upload.cloudflare_error === true) {
    return escape(`Cloudflare: ${upload.title}`);
  } else if (typeof upload === "string") {
    return escape(upload);
  } else {
    return null;
  }
}

// Get the validation errors returned by an API call as a single string.
// Equivalent to `@model.errors.full_messages.join('; ')`.
export function errorFromResponse(apiResponse, separator = "; ") {
  let errors = apiResponse.errors ?? {};

  return Object.keys(errors).map(attribute => {
    return errors[attribute].map(error => {
      if (attribute === "base") {
        return `${error}`;
      } else {
        return `${capitalize(attribute)} ${error}`;
      }
    });
  }).join(separator);
}

// Call a function after all Alpine.js components on the page have been initialized.
// Like jQuery's `$(document).ready()`, but for Alpine.js.
export function alpineReady(callback) {
  if (Alpine._initialized) {
    callback();
  } else {
    $(document).on("alpine:initialized", callback);
  }
}

$.fn.replaceFieldText = function(new_value) {
  return this.each(function() {
    if (this.undoStack) {
      // If the element is using the custom undo stack implementation, simply assign directly to the input's value.
      this.undoStack.save("danbooru.replaceFieldText");
      this.value = new_value;
    } else {
      // Otherwise, try using execCommand to preserve the browser's native undo stack.
      this.focus();
      this.setSelectionRange(0, this.value.length);
      let success = document.execCommand("insertText", false, new_value);
      if (!success) {
        // insertText is not supported by the browser.
        // Fall back to assigning to value.
        this.value = new_value;
      }
    }
  })
}

$.fn.selectEnd = function() {
  return this.each(function() {
    this.focus();
    this.setSelectionRange(this.value.length, this.value.length);
  })
}

Utility.copyToClipboard = copyToClipboard;
Utility.copyLink = copyLink;
Utility.printPage = printPage;
Utility.alpineReady = alpineReady;

export default Utility
