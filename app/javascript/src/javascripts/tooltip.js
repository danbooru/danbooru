import Notice from "./notice";
import { delegate, hideAll } from "tippy.js";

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

// A tooltip that loads its HTML from the server when it's shown, like the post or user tooltips. Subclasses set NAME and
// SELECTOR, and return the URL of the tooltip's HTML from `url`.
export default class Tooltip {
  static SHOW_DELAY = 500;
  static HIDE_DELAY = 125;
  static DURATION = 250;

  // If true, load the tooltip again each time it's shown, for tooltips that change often, like vote lists.
  static RELOAD = false;

  static instance = null;

  static initialize() {
    if (this.disabled()) {
      return;
    }

    this.instance = createTooltip(this.NAME, {
      target: this.SELECTOR,
      delay: [this.SHOW_DELAY, this.HIDE_DELAY],
      duration: this.DURATION,
      // Put tooltips for links inside other tooltips inside the outer tooltip, so the outer tooltip stays open while
      // the mouse is over the inner one.
      appendTo: reference => reference.closest(".tippy-box") ?? document.querySelector("#tooltips"),
      onShow: instance => this.load(instance),
      onHide: instance => instance._controller?.abort(),
      ...this.options(),
    });
  }

  // @return {Boolean} true if this tooltip is turned off for the current user.
  static disabled() {
    return false;
  }

  // @return {Object} Extra tippy.js options for this tooltip.
  static options() {
    return {};
  }

  // @param {Element} reference - The element the tooltip is for.
  // @return {String} The URL of the tooltip's HTML.
  static url(reference) {
    throw new Error(`${this.name} must define url()`);
  }

  // Called with the tooltip's HTML after it's loaded, before it's shown.
  // @param {String} html - The tooltip's HTML.
  static beforeShow(html) {
    return Promise.resolve();
  }

  static async load(instance) {
    if (instance.reference.closest("[data-tippy-root]") === null) {
      hideAll({ exclude: instance });
    }

    if (instance._loaded) {
      return;
    }

    instance._controller = new AbortController();
    instance.popper.classList.add("tooltip-loading");

    try {
      let response = await fetch(this.url(instance.reference), { signal: instance._controller.signal });
      if (!response.ok) {
        throw new Error(`HTTP error ${response.status}`);
      }

      let html = await response.text();
      await this.beforeShow(html);

      instance.setContent(html);
      instance.popper.classList.remove("tooltip-loading");
      instance._loaded = !this.RELOAD;
    } catch (error) {
      if (error.name !== "AbortError") {
        Notice.error(`Error displaying tooltip (${error.message})`);
      }
    }
  }
}
