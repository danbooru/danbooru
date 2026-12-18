import BetaFeature from './beta_feature';
import CurrentUser from './current_user';
import Notice from './notice';
import escape from 'lodash/escape';
import { createTooltip } from './utility';
import { hideAll } from 'tippy.js';

// The tooltip that shows a summary of the tag or wiki page when hovering over a tag link, or a link to a wiki page
// without a tag. See TagTooltipComponent.
export default class TagTooltip {
  // Tag links have `data-tag-name` on the link itself, or on the <li> around it in the sidebar tag lists.
  static SELECTOR = "a[data-tag-name], [data-tag-name] a.search-tag, a[data-wiki-page-title]";
  static SHOW_DELAY = 500;
  static HIDE_DELAY = 125;
  static DURATION = 250;
  static MAX_WIDTH = "25rem";
  static PRELOAD_TIMEOUT = 500;

  static initialize() {
    document.addEventListener("change", TagTooltip.onSettingsChange);

    if (TagTooltip.disabled()) {
      return;
    }

    createTooltip("tag-tooltip", {
      target: TagTooltip.SELECTOR,
      delay: [TagTooltip.SHOW_DELAY, TagTooltip.HIDE_DELAY],
      duration: TagTooltip.DURATION,
      maxWidth: TagTooltip.MAX_WIDTH,
      touch: false,
      // A tag link may be inside another tooltip. In that case, append inside that ancestor tooltip's .tippy-box
      // instead of the default #tooltips container.
      appendTo: reference => reference.closest(".tippy-box") ?? document.querySelector("#tooltips"),

      onTrigger: TagTooltip.onTrigger,
      onUntrigger: TagTooltip.onUntrigger,
      onShow: TagTooltip.onShow,
      onHide: TagTooltip.onHide,
      onHidden: TagTooltip.onHidden,
    });
  }

  // @return {Boolean} true if tag tooltips are turned off for this user.
  static disabled() {
    return !BetaFeature.enabled("tag_tooltips") || CurrentUser.data("disable-post-tooltips");
  }

  // Warn users who turn on tag tooltips in the Beta tab of their settings that they won't see them, because they've
  // turned on "Disable post tooltips", which turns off tag tooltips too.
  static onSettingsChange(event) {
    let input = event.target;

    if (input.matches("input[data-beta-feature='tag_tooltips']") && input.checked && CurrentUser.data("disable-post-tooltips")) {
      Notice.error(`Tag tooltips won't be shown because "Disable post tooltips" is turned on in your settings.`);
    }
  }

  // Hide the link's native title tooltip while our tooltip is open, so they don't overlap.
  static onTrigger(instance) {
    let title = instance.reference.getAttribute("title");

    if (title !== null) {
      instance._title = title;
      instance.reference.removeAttribute("title");
    }
  }

  static async onShow(instance) {
    // Hide other open tooltips, unless this tooltip is nested inside another tooltip
    if (instance.reference.closest("[data-tippy-root]") === null) {
      hideAll({ exclude: instance });
    }

    // skip if tooltip has already been rendered.
    if (instance.popper.querySelector(".tag-tooltip")) {
      return;
    }

    let tagName = instance.reference.closest("[data-tag-name]")?.dataset.tagName;
    let wikiPageTitle = instance.reference.dataset.wikiPageTitle;
    let url = `/wiki_pages/${TagTooltip.pathName(wikiPageTitle)}?variant=tooltip`;
    if (tagName) {
      url = `/tags/${TagTooltip.pathName(tagName)}?variant=tooltip`;
    }
    instance._controller = new AbortController();

    try {
      instance.popper.classList.add("tooltip-loading");

      let response = await fetch(url, { signal: instance._controller.signal });
      if (!response.ok) {
        throw new Error(`${response.status} ${response.statusText}`);
      }

      let html = await response.text();

      // Wait for the embedded thumbnail (if any) to finish loading before revealing the tooltip, so it
      // doesn't pop in a moment after the tooltip itself appears.
      await TagTooltip.preloadImage(html);

      instance.setContent(html);
      instance.popper.classList.remove("tooltip-loading");
    } catch (error) {
      if (error.name !== "AbortError") {
        Notice.error(`Error displaying tooltip for ${escape(instance.reference.textContent)} (error: ${escape(error.message)})`);
      }
    }
  }

  // @param {String} name - A tag name or wiki page title, like `fate/stay_night` or `2000`.
  // @return {String} The name escaped for a URL path. Numeric names get a `~` prefix, so they aren't read as IDs.
  static pathName(name) {
    if (/^\d+$/.test(name)) {
      name = `~${name}`;
    }

    return encodeURIComponent(name);
  }

  // @param {String} html - The tooltip's HTML, not yet attached to the document.
  // @return {Promise} Resolves once the tooltip's embed thumbnail (if any) has loaded, or after
  //   PRELOAD_TIMEOUT elapses, whichever comes first.
  static preloadImage(html) {
    let doc = new DOMParser().parseFromString(html, "text/html");
    let src = doc.querySelector(".tag-tooltip-embed img")?.getAttribute("src");
    if (!src) {
      return Promise.resolve();
    }

    let image = Object.assign(new Image(), { src });
    return Promise.race([
      image.decode().catch(() => null),
      new Promise(resolve => setTimeout(resolve, TagTooltip.PRELOAD_TIMEOUT)),
    ]);
  }

  static onHide(instance) {
    instance._controller?.abort();
  }

  // Restore the title if the mouse left before the tooltip was shown, since onHidden isn't called then.
  static onUntrigger(instance) {
    if (!instance.state.isVisible) {
      TagTooltip.restoreTitle(instance);
    }
  }

  static onHidden(instance) {
    TagTooltip.restoreTitle(instance);
  }

  static restoreTitle(instance) {
    if (instance._title !== undefined) {
      instance.reference.setAttribute("title", instance._title);
      delete instance._title;
    }
  }
}

$(document).ready(TagTooltip.initialize);
