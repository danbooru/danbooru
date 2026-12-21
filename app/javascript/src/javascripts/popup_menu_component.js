import { isModifiedClick } from './utility';
import { createTooltip } from './tooltip';

class PopupMenuComponent {
  static initialize() {
    createTooltip("popup-menu-tooltip", {
      target: "a.popup-menu-button",
      placement: "bottom-start",
      trigger: "click",
      appendTo: "parent",
      animation: null,
      content: PopupMenuComponent.content,
      onMount: PopupMenuComponent.onMount,
    });

    $(document).on("click.danbooru", ".popup-menu-content", PopupMenuComponent.onMenuItemClicked);
    // rails-ujs stops the click event on `remote: true` links before it reaches the handler above.
    $(document).on("ajax:before.danbooru", ".popup-menu-content", PopupMenuComponent.onMenuItemClicked);
    $(document).on("keydown.danbooru", ".popup-menu-content", PopupMenuComponent.onKeyDown);
  }

  static content(element) {
    let $content = $(element).parents(".popup-menu").find(".popup-menu-content");
    $content.show();
    return $content.get(0);
  }

  // Focuses the element marked with `data-autofocus` (like an emoji search box) when the menu is opened.
  static onMount(instance) {
    instance.popper.querySelector("[data-autofocus]")?.focus();
  }

  // Hides the menu when Escape is pressed inside it, like in an emoji search box. The global Escape shortcut doesn't
  // work inside text inputs.
  static onKeyDown(event) {
    if (event.key === "Escape") {
      $(event.target).parents("[data-tippy-root]").get(0)?._tippy?.hide();
    }
  }

  // Hides the menu when a menu item is clicked.
  static onMenuItemClicked(event) {
    if (isModifiedClick(event) || event.button === 1) {
      return;
    }

    let menuHideOnClick = $(event.target).parents(".popup-menu").data("hide-on-click");
    let itemHideOnClick = $(event.target).parents("li").data("hide-on-click");
    let hideOnClick = itemHideOnClick !== undefined ? itemHideOnClick : menuHideOnClick;

    if (hideOnClick) {
      let tippy = $(event.target).parents("[data-tippy-root]").get(0)?._tippy;
      tippy?.hide();
    }
  }
}

$(document).ready(PopupMenuComponent.initialize);

export default PopupMenuComponent;
