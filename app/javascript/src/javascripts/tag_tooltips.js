import BetaFeature from './beta_feature';
import CurrentUser from './current_user';
import Notice from './notice';
import Tooltip from './tooltip';

// The tooltip that shows a summary of the tag or wiki page when hovering over a tag link, or a link to a wiki page
// without a tag. See TagTooltipComponent.
export default class TagTooltip extends Tooltip {
  static NAME = "tag-tooltip";
  // Tag links have `data-tag-name` on the link itself, or on the <li> around it in the sidebar tag lists.
  static SELECTOR = "a[data-tag-name], [data-tag-name] a.search-tag, a[data-wiki-page-title]";
  static PRELOAD_TIMEOUT = 500;

  static disabled() {
    return !BetaFeature.enabled("tag_tooltips") || CurrentUser.data("disable-post-tooltips");
  }

  static options() {
    return {
      maxWidth: "25rem",
      touch: false,
      onTrigger: TagTooltip.hideTitle,
      onUntrigger: TagTooltip.onUntrigger,
      onHidden: TagTooltip.restoreTitle,
    };
  }

  static url(reference) {
    let tagName = reference.closest("[data-tag-name]")?.dataset.tagName;

    if (tagName) {
      return `/tags/${TagTooltip.pathName(tagName)}?variant=tooltip`;
    }

    return `/wiki_pages/${TagTooltip.pathName(reference.dataset.wikiPageTitle)}?variant=tooltip`;
  }

  // @param {String} name - A tag name or wiki page title, like `fate/stay_night` or `2000`.
  // @return {String} The name escaped for a URL path. Numeric names get a `~` prefix, so they aren't read as IDs.
  static pathName(name) {
    if (/^\d+$/.test(name)) {
      name = `~${name}`;
    }

    return encodeURIComponent(name);
  }

  // Wait for the embedded thumbnail (if any) to load before showing the tooltip, so it doesn't pop in a moment after
  // the tooltip appears. Gives up after PRELOAD_TIMEOUT.
  static beforeShow(html) {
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

  // Hide the link's native title tooltip while our tooltip is open, so they don't overlap.
  static hideTitle(instance) {
    let title = instance.reference.getAttribute("title");

    if (title !== null) {
      instance._title = title;
      instance.reference.removeAttribute("title");
    }
  }

  // Restore the title if the mouse left before the tooltip was shown, since onHidden isn't called then.
  static onUntrigger(instance) {
    if (!instance.state.isVisible) {
      TagTooltip.restoreTitle(instance);
    }
  }

  static restoreTitle(instance) {
    if (instance._title !== undefined) {
      instance.reference.setAttribute("title", instance._title);
      delete instance._title;
    }
  }

  // Warn users who turn on tag tooltips in the Beta tab of their settings that they won't see them, because they've
  // turned on "Disable post tooltips", which turns off tag tooltips too.
  static onSettingsChange(event) {
    let input = event.target;

    if (input.matches("input[data-beta-feature='tag_tooltips']") && input.checked && CurrentUser.data("disable-post-tooltips")) {
      Notice.error(`Tag tooltips won't be shown because "Disable post tooltips" is turned on in your settings.`);
    }
  }
}

$(document).ready(() => TagTooltip.initialize());
document.addEventListener("change", TagTooltip.onSettingsChange);
