import CurrentUser from './current_user';
import Notice from './notice';
import Tooltip from './tooltip';
import { hideAll } from 'tippy.js';
import 'tippy.js/dist/tippy.css';

export default class PostTooltip extends Tooltip {
  static NAME = "post-tooltip";
  static SELECTOR = "*:not(.ui-sortable-handle) > .post-preview .post-preview-image, .dtext-post-id-link";

  static disabled() {
    return CurrentUser.data("disable-post-tooltips");
  }

  static options() {
    return { touch: false, onCreate: PostTooltip.onCreate };
  }

  static url(reference) {
    if (reference.matches(".dtext-post-id-link")) {
      let id = /\/posts\/(\d+)/.exec(reference.getAttribute("href"))[1];
      return `/posts/${id}?variant=tooltip&preview=true`;
    }

    return `/posts/${reference.closest("[data-id]").dataset.id}?variant=tooltip`;
  }

  static onCreate(instance) {
    if (instance.reference === document.body) {
      return;
    }

    let title = instance.reference.getAttribute("title");

    if (title) {
      instance.reference.setAttribute("data-title", title);
      instance.reference.setAttribute("title", "");
    }

    // Only show the tooltip after the mouse has stopped moving inside the thumbnail.
    $(instance.reference).on("mousemove.danbooru", e => {
      instance.clearDelayTimeouts();
      instance.reference.dispatchEvent(new Event('mouseenter'));
    });
  }

  static async onDisableTooltips(event) {
    event.preventDefault();
    hideAll();

    if (CurrentUser.data("is-anonymous")) {
      Notice.info('You must <a href="/session/new">login</a> to disable tooltips');
      return;
    }

    await CurrentUser.update({ disable_post_tooltips: true });
    Notice.info(`Tooltips disabled; check your <a href="/settings">account settings</a> to re-enable.`);
    PostTooltip.instance[0].destroy();
  }
}

$(document).ready(() => PostTooltip.initialize());
$(document).on("click.danbooru.postTooltip", ".post-tooltip-disable", PostTooltip.onDisableTooltips);
