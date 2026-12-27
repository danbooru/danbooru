import { isModifiedClick, splitWords } from './utility';
import Cookie from './cookie';
import Alpine from '@alpinejs/csp';

// The `is:` metatags that match each rating.
const RATING_ALIASES = {
  g: ["general", "sfw"],
  s: ["sensitive", "safe", "sfw"],
  q: ["questionable", "nsfw"],
  e: ["explicit", "nsfw"],
};

// @param {Number} number - The number to check, e.g. a post's score.
// @param {String} value - The value to match, e.g. `5`, `<5`, `<=5`, `>5`, `>=5`, `1..5`, `1...5`, `..5`, or `5..`.
// @returns {Boolean} - True if the number matches the value.
function matchesNumber(number, value) {
  let [, first, dots, last] = value.match(/^([+-]?\d+)(\.\.\.?)([+-]?\d+)$/) ?? [];
  if (dots) {
    let min = Math.min(first, last);
    let max = Math.max(first, last);
    return number >= min && (dots === "..." ? number < max : number <= max);
  }

  let [, min, max] = value.match(/^(?:([+-]?\d+)\.\.|\.\.([+-]?\d+))$/) ?? [];
  if (min || max) {
    return min ? number >= Number(min) : number <= Number(max);
  }

  let [, operator, operand] = value.match(/^([<>]=?)?([+-]?\d+)$/) ?? [];

  switch (operator) {
  case "<": return number < Number(operand);
  case "<=": return number <= Number(operand);
  case ">": return number > Number(operand);
  case ">=": return number >= Number(operand);
  default: return number === Number(operand);
  }
}

// A blacklist represents a set of blacklist rules that match against a set of posts.
class Blacklist {
  // @param {HTMLElement} root - The root DOM element that contains the blacklist controls.
  constructor(root) {
    this.root = root;
    this.rules = [];
    this.posts = [];
  }

  // @param {Array<String>} rules - The list of blacklist rules.
  initialize(rules) {
    // Attach the blacklist instance to the root DOM element for access with `$("#blacklist-box").get(0).blacklist`
    this.root.blacklist = this;

    this.rules = rules.map(rule => new Rule(this, rule));
    this.initializeRulesWithoutHideMethod();
    this.apply();
    this.cleanupStorage();

    this.showAll = JSON.parse(localStorage.getItem(`blacklist.showAll`)) ?? false;
    this.autocollapse = JSON.parse(localStorage.getItem(`blacklist.autocollapse`)) ?? true;
    this.collapsed = JSON.parse(localStorage.getItem(`blacklist.collapsed`)) ?? this.enabled; // This comes last because it depends on blacklists being applied first.
  }

  // Apply all blacklist rules to all posts.
  apply() {
    this.rules.forEach(rule => rule.posts.clear());
    this.posts =$(".post-preview, .image-container, #c-comments .post, .mod-queue-preview.post-preview").toArray().map(post => new Post(post, this));
    this.posts.forEach(post => post.applyRules());
  }

  get enabled() {
    return this.visibleRules.every(rule => rule.enabled);
  }

  set enabled(value) {
    if (this.autocollapse) {
      this.collapsed = value;
    }

    this.rules.forEach(rule => { rule.enabled = Boolean(value) });
    this.posts.forEach(post => post.update());
  }

  // @returns {Boolean} - True if some but not all rules are enabled.
  get partiallyEnabled() {
    return this.visibleRules.some(rule => rule.enabled) && !this.visibleRules.every(rule => rule.enabled);
  }

  // Show the "Blacklisted" checkbox as partially checked when some but not all rules are enabled.
  //
  // @param {HTMLInputElement} checkbox - The checkbox to update.
  updateIndeterminate(checkbox) {
    checkbox.indeterminate = this.partiallyEnabled;
  }

  get showAll() {
    return this._showAll;
  }

  set showAll(value) {
    this._showAll = Boolean(value);
    localStorage.setItem(`blacklist.showAll`, JSON.stringify(value));
  }

  get blurImages() {
    return this.rules.some(rule => rule.hideMethod === "blur");
  }

  set blurImages(value) {
    this.rules.forEach(rule => { rule.hideMethod = Boolean(value) ? "blur" : "hide"; });
  }

  get collapsed() {
    return this._collapsed;
  }

  set collapsed(value) {
    this._collapsed = Boolean(value);
    localStorage.setItem(`blacklist.collapsed`, JSON.stringify(value));
  }

  get autocollapse() {
    return this._autocollapse;
  }

  set autocollapse(value) {
    this._autocollapse = Boolean(value);
    localStorage.setItem(`blacklist.autocollapse`, JSON.stringify(value));
  }

  // @returns {Boolean} - True if the blacklist box should be visible, i.e. if there are any visible rules.
  get visible() {
    return this.visibleRules.length > 0;
  }

  // @returns {Array<Rule>} - The set of rules that are currently visible (all rules if showAll is enabled, or only rules matching a post if not).
  get visibleRules() {
    return this.rules.filter(rule => rule.visible);
  }

  // @returns {Array<Post>} - The set of posts that are currently blacklisted by at least one rule.
  get blacklistedPosts() {
    return this.posts.filter(post => post.blacklisted);
  }

  get blacklistedPostCount() {
    return new Set(this.blacklistedPosts.map(post => post.post.dataset.id)).size;
  }

  // Give newly added rules the same blur setting as the existing rules.
  initializeRulesWithoutHideMethod() {
    let hideMethod = this.blurImages ? "blur" : "hide";
    this.rules
      .filter(rule => localStorage.getItem(`blacklist.hideMethod:${rule.string}`) === null)
      .forEach(rule => { rule.hideMethod = hideMethod; });
  }

  // Remove from storage any rules that have been removed from the blacklist.
  cleanupStorage() {
    Cookie.remove("dab");
    let prefixes = ["blacklist.enabled:", "blacklist.hideMethod:"];
    let keys = new Set(prefixes.flatMap(prefix => this.rules.map(rule => `${prefix}${rule.string}`)));

    Object.keys(localStorage)
      .filter(key => prefixes.some(prefix => key.startsWith(prefix)) && !keys.has(key))
      .forEach(key => localStorage.removeItem(key));
  }
}

// A post holds the set of blacklist rules that match the post. The post is blacklisted if any of the matching rules are enabled.
class Post {
  // @param {HTMLElement} post - The DOM element representing the post.
  // @param {Blacklist} blacklist - The blacklist that this post belongs to.
  constructor(post, blacklist) {
    this.post = post;
    this.blacklist = blacklist;
    this.rules = new Set();

    this.post.classList.add("blacklist-initialized");
    this.post.post = Alpine.reactive(this); // Attach the post object to the DOM element for access with `$("#post_123").get(0).post`
  }

  // Re-apply all blacklist rules on the post when a rule or the post changes.
  applyRules() {
    this.score = parseInt(this.post.getAttribute("data-score"));
    let rating = this.post.getAttribute("data-rating");
    let tags = splitWords(this.post.getAttribute("data-tags"));

    this.tagCount = tags.length;
    this.tags = new Set([
      ...tags,
      ...splitWords(this.post.getAttribute("data-flags")).flatMap(s => [`status:${s}`, `is:${s}`]),
      `rating:${rating}`,
      ...RATING_ALIASES[rating].map(s => `is:${s}`),
      `uploaderid:${this.post.getAttribute("data-uploader-id")}`,
    ]);

    this.blacklist.rules.forEach(rule => rule.apply(this));
    this.update();
  }

  // @param {String} term - A tag or metatag from a rule, e.g. `1girl`, `rating:q,e`, or `score:<5`.
  // @returns {Boolean} - True if the post has the tag, or matches any of the values in a metatag's list.
  matchesTerm(term) {
    if (term.startsWith("rating:")) {
      return term.slice("rating:".length).split(",").some(rating => this.tags.has(`rating:${rating}`));
    } else if (term.startsWith("score:")) {
      return term.slice("score:".length).split(",").some(value => matchesNumber(this.score, value));
    } else if (term.startsWith("tagcount:")) {
      return term.slice("tagcount:".length).split(",").some(value => matchesNumber(this.tagCount, value));
    } else {
      return this.tags.has(term);
    }
  }

  // @returns {Boolean} - True if the post is blacklisted, i.e. at least one rule matches the post and is enabled.
  get blacklisted() {
    return [...this.rules].some(rule => rule.enabled);
  }

  // Update the post when a blacklist rule is matched or toggled.
  update() {
    if (this.blacklisted) {
      this.hide();
    } else {
      this.show();
    }
  }

  get blacklistClass() {
    return Array.from(this.rules).some(rule => rule.hideMethod === "hide") ? "blacklisted-hidden" : "blacklisted-blurred";
  }

  // Hide the post when it's blacklisted.
  hide() {
    this.post.classList.remove("blacklisted-hidden", "blacklisted-blurred");
    this.post.classList.add("blacklist-initialized", "blacklisted-active", this.blacklistClass);

    // XXX We should be calling pause() on the video player component instead of on the <video> itself, but the component may not be initialized yet.
    let video = this.post.querySelector(".video-component video");
    if (video) {
      video.pause();
      video.currentTime = 0;
    }
  }

  // Unhide the post when it's not blacklisted.
  show() {
    this.post.classList.remove("blacklisted-active", "blacklisted-hidden", "blacklisted-blurred");
    this.post.classList.add("blacklist-initialized");
  }
}

// A rule represents a single line in a user's blacklist. It contains the set of posts that match the rule, and the tags
// that the rule requires, excludes, or optionally matches.
class Rule {
  // @param {Blacklist} blacklist - The blacklist that this rule belongs to.
  // @param {String} string - The rule string.
  constructor(blacklist, string) {
    this.blacklist = blacklist;
    this.string = string;
    this.tags = splitWords(string);
    this.require = [];
    this.exclude = [];
    this.optional = [];
    this.posts = new Set();

    this.tags.forEach(tag => {
      if (tag.charAt(0) === '-') {
        this.exclude.push(tag.slice(1));
      } else if (tag.charAt(0) === '~') {
        this.optional.push(tag.slice(1));
      } else {
        this.require.push(tag);
      }
    });
  }

  // A rule is visible if all rules are visible or if it matches at least one post, regardless of whether the rule is enabled or not.
  get visible() {
    return this.blacklist.showAll || this.posts.size > 0;
  }

  // @returns {Number} - The number of distinct posts matching this rule. A post can appear more than once on a page.
  get postCount() {
    return new Set(Array.from(this.posts, post => post.post.dataset.id)).size;
  }

  get enabled() {
    return JSON.parse(localStorage.getItem(`blacklist.enabled:${this.string}`)) ?? true;
  }

  set enabled(value) {
    localStorage.setItem(`blacklist.enabled:${this.string}`, JSON.stringify(value));
    this.posts.forEach(post => post.update());
  }

  get hideMethod() {
    return JSON.parse(localStorage.getItem(`blacklist.hideMethod:${this.string}`)) ?? "hide";
  }

  set hideMethod(value) {
    localStorage.setItem(`blacklist.hideMethod:${this.string}`, JSON.stringify(value));
    this.posts.forEach(post => post.update());
  }

  toggle() {
    this.enabled = !this.enabled;
  }

  // Toggle the rule when its link is clicked. Let the browser handle ctrl+clicks and other modified clicks.
  //
  // @param {MouseEvent} event - The click event.
  onClick(event) {
    if (isModifiedClick(event)) {
      return;
    }

    event.preventDefault();
    this.toggle();
  }

  // @param {Post} post - The post to check against this rule.
  // @returns {Boolean} - True if the rule matches the post.
  match(post) {
    return this.require.every(term => post.matchesTerm(term))
      && (this.optional.length === 0 || this.optional.some(term => post.matchesTerm(term)))
      && !this.exclude.some(term => post.matchesTerm(term));
  }

  // Apply this rule to a single post.
  apply(post) {
    if (this.match(post)) {
      this.posts.add(post);
      post.rules.add(this);
    } else {
      this.posts.delete(post);
      post.rules.delete(this);
    }
  }
}

Blacklist.Post = Post;
Blacklist.Rule = Rule;

// The blacklist box. Used as `x-data="blacklistComponent($root)"`.
Alpine.data("blacklistComponent", (root) => ({
  blacklist: new Blacklist(root),
}));

export default Blacklist;
