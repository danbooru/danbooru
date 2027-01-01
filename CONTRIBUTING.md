# Contributing

Thanks for helping out! This page explains how to get started contributing, followed by a detailed list of common mistakes, based on bugs we've fixed before.

## Quick start

**Before you start:** set up your development environment with [docs/README.md](docs/README.md). The easiest way is to open the project in a [Dev Container in VS Code](docs/README.md#visual-studio-code), or in [Codespaces on GitHub](docs/README.md#codespaces).

**How to make a change:**

1. Write a test first. Writing tests first makes it easier to test your code as you work.
2. Make the change.
3. Run the tests for the files you changed (`bin/rails test <file>`).
4. Once it works, run the tests for the whole project to make sure nothing else broke.
5. Write a commit message (see [Commit messages](#commit-messages)), then open a pull request (see [Issues and pull requests](#issues-and-pull-requests)).

**The rules that matter most:**

- **Don't trust user input.** Validate it, limit its size, and escape it.
- **Be mindful of performance.** Watch out for introducing too many new database queries, doing slow work during web requests, and handling huge or pathological inputs.
- **Don't cause errors in views.** An exception while rendering breaks the whole page for everyone who views it.
- **Include tests for every change you make.** Bug fixes need tests proving that the bug is fixed, and new features need tests proving that they work, including in the error paths. The rare exception is a bug no simple, reliable test can reproduce (see [Tests](#tests)).

**How to use the rest of this page:** it's a reference, not something to read top to bottom. Skim the section for the area you're changing. Most rules link to examples of fixes for that mistake.

Existing code doesn't always follow these rules. Try to follow them in new code, but don't mix unrelated cleanups into your change.

- [Issues and pull requests](#issues-and-pull-requests), [Commit messages](#commit-messages), [Code style](#code-style)
- [General](#general), [Controllers and API](#controllers-and-api), [Models and database](#models-and-database), [Database design](#database-design), [Migrations and deploys](#migrations-and-deploys), [HTML](#html), [Javascript](#javascript), [CSS](#css)
- [Background jobs](#background-jobs), [Files, HTTP, and external commands](#files-http-and-external-commands), [Tests](#tests), [Source extractors](#source-extractors), [DText parser](#dtext-parser)
- [Security](#security), [Further reading](#further-reading)

## Issues and pull requests

**Reporting bugs and requesting features:**

- Search [existing issues](https://github.com/danbooru/danbooru/issues) first, and comment there instead of opening a duplicate.
- Open a [new issue](https://github.com/danbooru/danbooru/issues/new) for each bug or request. Don't bundle unrelated problems into one report.
- For bugs, include the URL, what happened, the error message, and the steps to reproduce it. You can use https://testbooru.donmai.us to test or demonstrate things instead of the main site.
- Report security vulnerabilities privately. See [SECURITY.md](SECURITY.md).

**Submitting pull requests:**

- For large changes, open an issue first to discuss the approach.
- Include tests. Bug fixes need a test that reproduces the bug, unless no simple, reliable test can (see [Tests](#tests)).
- Run the tests and linters for the files you changed before opening the pull request, and make sure they pass.
- Consider using an AI agent to review your code, especially for bugs, performance problems, and security issues. They should not be trusted blindly, but they can help you navigate the code or find things you missed.

**Pull request titles and descriptions:**

- Title it after what the PR is mainly for, as a plain sentence with normal capitalization, without the commit's `area:` prefix or a trailing period, like `Make autocomplete faster`, even if it fixes some bugs along the way. A one-commit PR takes its commit's title, like `Fix deleted comments showing in search`.
  - Use `Fix #XXX: <Issue title>` when the PR fixes that issue, even if the fix is spread over several commits. When the issue is only one of several things the PR fixes, give the PR a general title.
  - Name the issue in the description too, even when it's in the title. Either start with `Fix #XXX: <Issue title>:`, followed by the bullets that fix it, or end with `Fixes #XXX.`
- Keep the description short. Say what the PR is mainly for if the title doesn't already, then list what changes for users. Describe fixes by their visible symptom, and leave the cause, the commit that caused the bug, how you found it, and lists of the files or methods you changed to the commit messages. Write it for a reader who hasn't seen the commits, instead of pasting the commit messages together.
- Introduce every list with a line ending in a colon, like `Ignore spaces before and after:`, with bullets that read on from it. Don't start a description with a bare list.
- List bug fixes as bullets in the imperative, like `- Fix tag searches timing out when the tag has many aliases.`, not `- Tag searches no longer time out ...`. Group similar fixes under a short heading, like `Fix these links being tagged bad_source:`, with a short bullet for each case. When listing each case wouldn't help a reviewer, like 500 errors from malformed params on many pages, sum them up in one sentence instead, like `Fix 500 errors when params have the wrong type on post searches, dmails, and related tags.` Put minor fixes under `Also fix:`, and list improvements, like making something faster, apart from bug fixes.
- Give an example input, like the URL, search, or param, where it helps reviewers try a fix and see what changed. Check that each example really behaves the way you describe, and describe what actually went wrong, not a nicer-sounding version of it.
- List breaking API changes under `**API changes:**`, with an example. Say why the change was needed if it isn't obvious.
- Say what has to happen when it's deployed: the PR that has to be merged first, anything it shouldn't be merged before, and commands to run afterwards, like a `script/fixes/` script.
- Say whether a fix is a workaround, or makes something slower.
- Update the description when you push commits that change what the PR does.

**Commits in a pull request:**

- Make the PR a series of small, logical commits that are each easy to review on their own. Each commit makes one change, with a message that follows [Commit messages](#commit-messages). Don't mix together unrelated fixes, refactoring, or formatting changes.
- Don't split a change into tiny commits that only make sense together. Squash fixups, review fixes, and follow-ups like "test X", "rename X", or "fix typo in X" into the commit they belong to, before opening the PR and when addressing review.
- Order the commits so each builds on the ones before it: changes that later commits need come first, like a helper they use, then the changes that use them, grouped by area. Test and CI changes that no later commit needs, like a cleanup of existing tests, go last.
- When you squash or reword commits, write each message fresh for the whole commit, instead of joining the old messages together.
- Rebase your branch on `master` instead of merging `master` into it.

**Stacked pull requests:**

- Split changes that need a migration into stacked pull requests, one per deployment stage (see [Migrations and deploys](#migrations-and-deploys)).
- Split a long PR with several themes, like one with well over ten commits, into stacked PRs of related commits that can each be reviewed on their own. For example, put shared fixes in one PR, and the per-page fixes that use them in the next.
- Put a risky change, or a change to how something works, like a redesigned form, in a PR of its own, so it can be reviewed, deployed, and reverted on its own.
- Base each PR in the stack on the one before it, and say which one it builds on (`Builds on #XXX.`). From a fork, where you can't base a PR on another PR's branch, base it on `master` instead, and say that it includes the commits of the PR it builds on and should be merged after it.

## Commit messages

Commit messages are skimmed, so write a short, plain-English summary of what changed and why. The diff already shows how.

**Title:**

- Write `<area>: <description>.`, e.g. `posts: fix N+1 queries for child post previews.` Reuse an area from past commits, and stay within 72 columns.
- If the commit fixes an issue, use `Fix #XXX: <Issue title>` instead. If that's only a small part of the commit, put `Fixes #XXX: <Issue title>` on the last line of the body.
- For bug fixes, say what was broken, not how you fixed it: `comments: fix commenters being able to undelete moderator-deleted comments.`, not `comments: check the saved deleted status when updating comments.`

**Body:**

- Say what changed for users first, in the imperative, like a changelog entry. Then give the cause of the bug or the reason for the change in its own paragraph, unless it's obvious.
- One to three sentences is enough for most commits. If the title says it all, leave the body out. Large changes can take more, like an example of how to use something new.
- Leave out small related changes, edge cases, and how the code works.
- Name the exact page, URL, search, or param affected, like `/media_assets/1234` or `search[created_at]=20211105`.
- Mention what people need to know before upgrading, like breaking API changes or scripts to run. Put commands on an indented line of their own.
- Keep paragraphs to 1-3 lines, wrapped at 100 columns. Put a line ending in a colon before every list.
- For security fixes, don't explain how to exploit the bug. Link to the private issue instead, like `Fixes danbooru/danbooru-security#280.`
- End bug fixes with `Fixes: <commit>`, naming the commit that caused the bug, if you're sure of it.

For example:

```
pools: respect "show deleted posts" setting in collection pools.

Fix deleted posts not being visible inside collection pools when the "show deleted posts" account
setting was turned on.
```

```
bans: add rate limits.

Add rate limits for bans and IP bans to limit damage in case a mod account gets hacked.
```

```
dtext editor: fix autocompleting tags with dashes.

Fix autocompleting character or copyright tags converting dashes to spaces in the DText editor.

This was because the tag was converted to a wiki title before it was inserted.
```

```
tests: remove unused fixtures.
```

## Code style

- Keep it simple. Don't introduce unnecessary abstractions, indirections, metaprogramming, or helper methods. Avoid introducing constants or helper methods that are only used in one place, unless it helps readability.
- Add explanatory comments rarely. Most code should explain itself through clear names and structure. Comment only when a reader would otherwise misunderstand the code or "fix" it into a bug: when it doesn't take the obvious approach, or does something for a reason you can't see from the code, like a query plan, a limit of another library or service, or a security concern. Say why, not what, in a line or two.
  - Good: `# A UNION is faster than an OR for this query because the OR results in a full table scan.`, `# Cached in place of the post IDs for searches with no results, because Redis can't store empty sets.`, `# Match the address itself, not the normalized one, so a bounce for foo-x@yahoo.com doesn't affect foo@yahoo.com.`
  - Bad: comments that restate the code (`# Iterate across each entry in the archive.`, `# First try an exact match`), mark what you just changed, describe how the code used to work or the bug that led to it, or narrate how you reasoned your way to it. Put that in the commit message ([4e8d69fe4]).
  - Before keeping a comment, ask whether someone who deleted it would make the code worse. If not, delete it.
  - This is about comments inside code. Document public methods with inline RBS comments, as below.
- Put a concrete example of the data in a comment next to complicated regexes, URL parsers, HTML or JSON parsing, and complex data structures, so readers can see what the code handles without working it out.
- Document public methods with inline RBS comments, not YARD: `# @rbs name: String -- what it is` for each argument and `# @rbs return: Site? -- what it returns`, or `#: Array[Site]` after `def` for short ones. Check the files listed in the `Steepfile` with `bundle exec steep check`.
- Update the folder's `README.md` when you change how its code fits together.
- Avoid loops that build up results with mutation. Prefer functional transformations like `map`, `select`, and `sum`, and immutable data instead. A plain loop is fine when it's clearer, like checking each item and raising an error on the first bad one.
- Use `memoize` for expensive methods that are called more than once, like ones that make HTTP requests. Repeated database queries are usually cached already. Don't memoize values that can change, since then you have to remember to clear the cache whenever they do.
- Avoid `method_missing`, `define_method`, and other metaprogramming that makes code hard to search for.
- Avoid adding methods to core classes (like `String` in `config/initializers/core_extensions.rb`) unless really necessary.
- Don't name attributes or methods after Ruby or Rails methods, like `hash`, `*_changed?`, or `*_was`. They silently override the built-in method, and code that relies on it breaks ([e916aa811], [571f35de4]).
- Use parentheses around method call arguments (`foo(bar, baz)`), but leave them off macro-style calls like `validates :name`, `has_many :posts`, `before_action :foo`, or `assert_equal`.
- Lint the files you changed with `bin/rubocop`, `npx eslint`, or `npx stylelint`. Fix the errors you introduced, but not unrelated errors that were already there.
  - Some rules on this page are checked by custom cops in `lib/rubocop/cop/danbooru`. Don't add files to their `Exclude` lists in `lib/rubocop/danbooru/config.yml` to get around them.

## General

- Don't trust user input. Anything from params, headers, cookies, uploaded files, URLs, or other sites can be malicious. Validate it, and limit its size ([2f37b8773], [bda798258]).
- Ask how a malicious or compromised account at each level (member, builder, mod, admin) could abuse every change you make. See [Security](#security).
- Use the existing helpers for escaping, sanitizing, and URL checks (Rails escaping, DText, `Danbooru::Http.external`, `ExternalCommand`, `local_path`) instead of writing your own ([e18055917]).
- Fix the cause of a bug, not its symptom. Don't work around it, or keep fallbacks that hide it. Remove old workarounds once the cause is fixed.
- When you fix a bug, look for the same bug in code that does the same job, and fix it there too ([643809a6c], [53b44c5c1]).
- When building DText, HTML, or URLs from text, escape each value for where it goes (link text, URL path, or query string), and escape it last, after every other change to the text. A later step, like collapsing whitespace, can undo the escaping ([3ffa2cc22], [5028ff3ea], [a6267c197]).
- Handle missing data: nil values, empty tables, and deleted users or posts ([584940b12], [19ada3939], [027637401]).
- Rescue only the specific errors you expect. Rescuing `Exception` or `StandardError` and carrying on makes failures disappear silently ([d73895312], [2b8767d7f], [3414d27c7]).
- Log unexpected errors with `DanbooruLogger.log` when you rescue them and carry on, so they don't go unnoticed.
- Test `rescue` blocks and error pages. A bug in the handler hides the original error or crashes the error page ([a1d4408c2], [627e8e101], [ece0b1b17]).
- Normalize the same input the same way everywhere. Use Rails' `normalizes`, and watch for Unicode when changing case ([cf4b86950], [a139d31c1], [057125161], [db7623feb], [21c0d55aa]).
- Don't rely on the current user implicitly. Use `current_user` in controllers and `CurrentUser.user` in views, and pass the user in explicitly everywhere else: models, components, and service objects. Implicit current users make code harder to understand and test, and background jobs and the console don't have the user who made the request. Don't use default arguments that fall back to the current user, and use `system_tag_match` for internal post searches, not `user_tag_match`, which depends on the current user's settings ([361936d5b], [eca4eac5e], [92e4635af], [ce0550569]).
- Be careful with Unicode input. Normalize text to NFC before storing or comparing it (most text fields already do this with `normalizes`). Use NFKC only when lookalike forms should count as the same, like wiki page titles. Don't normalize URLs, because servers treat differently encoded paths as different ([cac1b93fa]). Watch out for lookalike, invisible, and zero-width characters, and normalization differences in tag names, usernames, and URLs.
- Don't use `/regex/i` when you expect ASCII input. Ruby does Unicode case folding, so `/s/i` matches `ſ` and `/k/i` matches the Kelvin sign `K`. Use explicit character classes like `[a-zA-Z]` instead.
- Use `[[:space:]]` instead of `\s`, and `VisibleStringValidator` instead of `blank?`. `\s` misses Unicode spaces, and both `[[:space:]]` and `blank?` miss zero-width and other invisible characters ([03abbd068], [6966b74e1], [d9dc84325]).
- Anchor validation regexes with `\A` and `\z`, not `^` and `$`, which match on any line ([d76d54369], [dcefb842d]).
- Don't assume text from HTTP headers, external programs, file metadata, or decoded URLs is valid UTF-8. Convert it with `encode("UTF-8", invalid: :replace, undef: :replace)` before using it. `force_encoding` alone doesn't fix invalid bytes ([8813970ed], [43a8adbde], [b48161783], [396590321]).
- Use `Time.zone` or `Time.zone_default`, not `Date.today`, `Date.current`, or `Time.now`. Always be clear about whether you're working in the user's time zone or the site's time zone.
  - `Time.zone` is the current user's time zone inside requests, or the site's time zone outside of requests, like in background jobs. Use it for things that should be in the user's time zone, like searching dates or displaying times.
  - `Time.zone_default` is the site's time zone. Use it for things that shouldn't rely on the current user's time zone, like cached responses shared by all users.
- Don't parse dates from user input with `Date.parse` or `String#to_date`. They guess a date from almost any text, so `"1.month.ago".to_date` returns today's date. Use `String#parse_date!`, which raises `Date::Error` for anything that isn't a date.
- When the user gives a date without a time, match the whole day in their time zone, including in ranges, lists, and reports, not only midnight ([a57e33171], [75c9fe0e7], [d28dba6e5]).
- Make code work, or fail cleanly, when optional services, API keys, or config values aren't set, as in a fresh install or in tests ([3f35a9ab6], [127e4e385], [4c55c809b], [432b3e19a]).
- Make pages degrade, not crash or hang, when Redis, Postgres, or another service is down or slow. Use short connect timeouts, and stop trying for a while after repeated failures, so each lookup doesn't wait out its own timeout and tie up Puma threads ([22e6b0a72], [d1bd7fd7a], [22f2eea45]).
- Add new config options to `config/danbooru_default_config.rb` with a safe default and a comment explaining them, and read them with `Danbooru.config`, not `ENV`. People running their own instance configure their site there.
- Don't hardcode the site name, the domain, or settings that only fit our own site, like "Danbooru" or `danbooru.donmai.us`. Use `Danbooru.config` (`app_name`, `canonical_url`) instead ([dbb9e45d1], [e9a21d238]).
- Never commit secrets, `.env` files, or local config like `config/danbooru_local_config.rb`.
- Don't add a gem or npm package for something existing code or the standard library already does, or that would only take a few lines of code to write ourselves. Do add one when it would be less work to maintain than our own implementation.
- Wrap gems in our own classes, like `Danbooru::Http` and `MediaFile`. That way we control the interface, and can handle breaking changes, swap to a different gem, or add missing utility methods in one place.
- Check changelogs for breaking changes before upgrading dependencies. See the `update-dependencies` skill ([999f050dd], [3069db2e5], [0ef8e2dc8]).

## Controllers and API

- Keep controllers thin. An action should only handle the request: authorize the user, read and check the params, call the model, and render or redirect. Put rules about the data, like what states a record can move between or what happens when it changes, in the model, so every path that changes the record follows them.
- Give actions the same shape as the other controllers': `authorize`, find or build the record (through `visible` for existing ones), save it with `permitted_attributes`, then `respond_with`. If an action needs much more than that, move the extra logic into the model or a service object. See `app/controllers/README.md`.
- Follow the [Security](#security) rules for every action: use `authorize` and `permitted_attributes`, hide the same things in the API as in HTML, don't redirect to user-supplied URLs, and rate limit write and expensive read endpoints.
- Test every new action with each relevant user level. It should work for the levels that can use it, and be denied for the levels that can't.
- Use RESTful routes and the standard actions (`index`, `show`, `create`, `update`, `destroy`) instead of custom actions.
- Make helper methods in controllers private. Rails treats public methods as actions, and `protected` doesn't apply inside `concerning` blocks ([63eb593ae]).
- Use `respond_with`, so the action works as HTML, JSON, and XML like every other page.
- Add search params through the model's `search` method and the `Searchable` helpers, so they work like every other search.
- When the controller and the view both depend on a param, check it once in the controller and pass the result to the view. If they check it differently, odd values like a blank param make them disagree, for example about whether the page can be cached ([377e11f13], [8d37bd3b5]).
- Handle bad search params the same way everywhere:
  - Return a 422 error for malformed values that can't be parsed, like `search[is_deleted]=abc`, `search[name][x]=1`, or an invalid date. Say what's wrong in the error message. Never ignore a filter you can't parse. That returns more results than the user asked for, which can make an API script act on the wrong records ([2edaaf716], [f15c285dc]).
  - Return no results for well-formed values that don't match anything, like a user or tag that doesn't exist. Don't skip the filter ([7a7bebd02], [ad22e42e6], [be27423af], [3691404a8]).
  - Ignore unknown params, so old clients keep working when params are renamed or removed. Options that only change how results are displayed, like a report's chart mode, can fall back to their default.
  - Parse every form of a search param the same way. `x`, `x_not`, `x_gt`, and the matching metatag should accept the same values, so a value that works in one doesn't fail or match different records in another.
  - Reject or clamp numbers, dates, and strings past what Postgres accepts, like integers too big for the column, far-off dates, or strings too long for Postgres functions or indexes, including computed values. Postgres raises an error instead of matching nothing, so the request returns a 500 ([49e067696], [65989b6e0], [913b5cd45], [abd0e8e71]).
- Expect any param to be a string, an array, or a hash (`?id[]=1`, `?id[x]=1`), including params read in model `search` methods and `*_matches` scopes. Check the type before calling string methods on it, and test actions with array and hash values.
  - Check types with an allowlist, like `value.nil? || value.is_a?(String) || value.is_a?(Integer)`, not by rejecting arrays and hashes. JSON request bodies can also contain booleans and floats.
  - Model setters and `normalizes` blocks get these values too, as they come from `permitted_attributes`, so don't call string methods on them without checking the type ([4138714a5], [4c545c1cd]).
- Use `params.expect(:post_id)` for required scalar params, instead of `params[:post_id]` or a hand-written type check. It returns a 400 error if the param is missing, blank, an array, or a hash.
  - For optional params, check that they're present first: `name = params.expect(:name) if params[:name].present?`. This treats an empty array (`?name[]`) like a missing param. When that would return more results or do something else than the user asked for, check the type instead, like `PostsController` does for the `tags` param.
  - For one key of a nested param, use `params.expect(user: [:level]).fetch(:level)`. This doesn't reject blank values.
  - Add `.to_s` when the code needs a string. `expect` also accepts numbers and booleans from JSON bodies, and uploaded files.
  - Don't use it for `search[...]` params, which return a 422 error for malformed values, or when a blank value has to be handled differently from a missing one. Raise `ActionController::BadRequest` yourself when `expect` doesn't fit.
- Pass the record to constructors (`post: Post.find(...)`), not the ID (`post_id: params[:post_id]`). `Model.find` returns an array when it's given an array, and an ID that doesn't exist leaves a nil association that crashes later.
- Handle bad or missing params in every action, and return the right 4xx error, not a 500: 400 for malformed params (search params get a 422, as above), 404 for records that don't exist, and 422 for records that fail validation. Only `Searchable` raises `Searchable::SearchError`. Slice the keys you expect instead of passing `search_params` straight into a constructor ([990bc2345], [cecb0990e]).
- Test HEAD requests, `.json`, `.xml`, and unknown extensions, not only HTML GETs. Keep the format when redirecting, and only set flash notices for HTML responses ([1292e7393], [35dfc704b], [99a1a408c], [43e84a043]).
- Don't change state on GET requests. Use POST, PUT, or DELETE, so links and `<img>` tags can't trigger the action ([08a784f78]).
- Check that the JSON and XML API return the same records as the HTML page ([788c372cd]).
- Test new API attributes and associations with `only=`, including nested associations that are empty or nil ([b7a1747cd], [65dbfcf55], [3312030ce]).
- Truncate flash notices and other session data that contain user content. Session cookies are limited to 4KB ([814947b33], [4e1a8cda9], [82c08c9fa]).
- Write error messages that tell users what went wrong and what to do about it, not just "invalid".
- Make error pages and early callbacks work without `CurrentUser.user` or the database ([5f56d9cd8], [0d69c0324], [87115a479]).
- Add an `id:` constraint to routes whose IDs are names (wiki titles, tags, IPs). Otherwise Rails reads anything after a dot as the format ([a653513e0]).

## Models and database

- Keep models about their data: attributes, associations, state, validations, scopes, and search. Put rules about the data in the model, not the controller, so every path that changes the record follows them:
  - Check rules with validations, so they fail before anything is saved.
  - Normalize input with `normalizes`, not in the controller or a callback, so values are cleaned the same way whether they're assigned, saved, or used in a query (see [General](#general) for Unicode and case).
  - Keep the record's own data consistent with `before_*` callbacks, like setting derived fields.
  - Put side effects of a change, like queueing jobs, sending emails, or logging mod actions, in callbacks too, so they happen on every path that makes the change. Use `after_commit` for ones that can't be taken back (see below).
- Move complex logic out of models that get too long, into service objects in `app/logical` (see `app/logical/README.md`). Good candidates are multi-step processes, logic that spans several models, and code that talks to other services or programs.
- Group related methods inside a model with `concerning` blocks. Add new methods to the matching block instead of the end of the class.
- Don't interpolate values into SQL strings, even ones you think are safe. Use `where` with a hash or bind params, `where_like`/`where_ilike` from `Searchable` for `LIKE` patterns, and Arel for subqueries and `ORDER BY` instead of interpolating `to_sql` ([4fb2894f0], [5c0b3557d]).
- Preload associations used in views to avoid N+1 queries ([c2da8e485], [de6f386e9], [808fe0411]).
  - Avoid association lookups in policies. These may run once for every record on the page, so a lookup there is an N+1 query everywhere the policy is used. If you must add one, find every caller of the policy, preload the association, and check the queries on each of those pages and API endpoints ([a0638daf1]).
- Use `with_lock` (or `locked_update`) to lock records before reading, modifying, and writing them back, e.g. when appending to an array or string column. Otherwise concurrent edits can overwrite each other ([31b58e17b], [80e115b60], [06e12973e]) or both get past the check ([f286cb003], [5110b4bfa], [f0a593609], [e72446463], [a1ae09a18]).
  - Use `with_lock`, not `lock!`, outside a transaction. `lock!` doesn't lock anything without one ([7a24d08bb]).
  - Lock multiple rows in a consistent order with `order(:id).lock`. Otherwise concurrent transactions can deadlock ([aeb5edaff]).
  - Check preconditions inside the lock, not before it ([651dfc095]).
- Put permission checks in the policy, and call it from the controller, where the current user is known. Avoid permission checks in models, which shouldn't depend on who the current user is. Make sure every path that changes the record goes through the policy, including the API, metatags, reverts, undeletes, and bulk edits ([0006b76c4], [fb91bbc6c], [7726e85e3], [96a468b51]).
- Don't use `update_attribute`, `update_column`, or `update_columns` for user changes. They skip validations and callbacks, so they skip lock and permission checks too ([010008eab], [07921d2c8]).
- Check the plans of new queries on large tables with `EXPLAIN` on production-sized data. If you can't, ask a maintainer to. Queries that are fast in development can time out in production ([99416d47b], [d34592650], [5f6fc9f3e]).
- Use `find_each` to iterate over large tables, not `.all.each` or `.map`.
- Use `exists?` on relations that aren't loaded yet, and `size` or `present?` on relations that are. `exists?` and `count` always query the database again.
- Update cached counts (`*_count`, `has_children`) on every code path that changes them, including delete, undelete, expunge, and bulk updates. Use `update_counters` or SQL increments in the same transaction, not read-modify-write in Ruby ([5baeb3eec], [69facb22b], [1ec02dbe4], [e8b92781c]).
- Recompute derived flags and limits (`is_banned`, upload limits) from the source records on every change, not in one place ([0d03e7c5c], [0b3d95c73], [1d5bb39cc]).
- Don't keep database transactions open during slow work, like HTTP requests, external commands, file processing, or updating many records. Long transactions hold locks that block other requests, and can deadlock ([463e6d7b4]).
- Remember that Rails saves records and runs their callbacks inside a transaction. Once the row is written, other writes to it are blocked until the transaction commits, so slow work in callbacks holds that lock and can cause deadlocks. Before the row is written, other writers aren't blocked, so lock the record explicitly if it mustn't be changed concurrently.
- Check that saves of other records in callbacks work. A plain `save` or `update` fails silently when the other record has old data that doesn't pass current validations, so update derived columns in SQL instead ([14f6156e0], [6d8f705ec]). Use `save!` or `create!` for records the code creates on its own, so a failure raises instead of being dropped ([d7284117d]).
- Use `after_commit`, not `after_save` or `after_destroy`, for side effects that can't be taken back, like sending emails, deleting files, or calling services. Otherwise they happen even if the transaction rolls back ([b27f98dc5], [8fff3315f], [88d14b30e]).
- Don't create a new version or change `updater_id` when nothing changed ([4b635628c], [bb5f29111], [160829d26]).
- Don't set `updater_id` or `*_ip_addr` with `||=`. A default or the previous value may already be there, so the edit gets credited to the wrong user ([feb3ec075], [02122343c], [3dc854c0c]).
- Add `id` as a tiebreaker when sorting on a non-unique column. Otherwise rows come back in random order and pages overlap ([d74eda2b9], [6ad774b93], [57c4d2a54], [5ea61c692]).
- Qualify column names in raw SQL strings (`where("created_at > ?")`, `order("id desc")`) with the table name, or use hash syntax. Bare names become ambiguous when the query is joined ([ad3f3fdce], [638696235], [49d18e64e], [120434bb9]).
- Watch out for string vs. symbol keys in JSON columns. Hashes loaded from the database have string keys ([0ef8e2dc8]).
- Use `PostQuery#posts_with_timeout` for post searches embedded in other pages (wiki, artist, or profile previews), so a slow search doesn't time out the whole page ([e5b2adc37], [461da6505]).
- Check self-referencing data (parent posts, implications, nested extractors) for cycles and unlimited depth. Check the whole chain, not only direct self-references ([1183341a4], [6fdc41a1b], [365e04b5f], [fde15d979]).
- Add a maximum length validation to every string and array attribute users can edit ([58e471948], [02ba1e37b], [c3f834f79], [46027e9eb]).
- Validate the value the user sent for integer attributes, with `numericality: { only_integer: true }` or by checking `*_before_type_cast`. Rails casts `"1abc"`, `"1.9"`, and `true` to 1 and `"abc"` to 0 before validations run, so `inclusion:` and `presence:` accept them ([643809a6c], [53b44c5c1], [f7002aab2]).
  - Declare `attribute :id, :id` in every model, or `attribute :id, :id, limit: 8` if the column is a bigint. Do the same for foreign keys users can set, like `attribute :post_id, :id`. The `:id` type casts anything that isn't a whole number to nil, so required associations fail with a "must exist" error. For optional ones, check `*_before_type_cast`, or a malformed ID clears the association without an error.
- Validate booleans users can set with `boolean: true`, without an `if:`, because setting a field that's already true to `"no"` doesn't count as a change. It refuses blank and unknown values. Rails casts any string it doesn't recognize to true, even `"no"`, so `inclusion: { in: [true, false] }` accepts it.
- Use enums for status and category columns, and watch out for how Rails handles unknown values:
  - Declare enums that users can set with `validate: { if: -> { new_record? || x_changed? } }`. Without it, an unknown value raises `ArgumentError`, and the request returns a 500 ([00db70a52], [025943c61]).
  - Don't pass user input straight to `where(x: ...)` on an enum. Rails turns unknown names into `IS NULL`, which matches the wrong rows ([4217952d0]).
  - Set defaults in the model with the enum's `default:` or `attribute :x, default:`, not in the database. Unlike database defaults, model defaults make `x_changed?` true on new records, so `if: :x_changed?` validations run on create too. Don't give a default to values the user has to choose, like a post's rating.
  - Compare enum attributes, `*_was`, and params to strings, or use the enum's predicates (`pending?`), not symbols. Rails returns them as strings, so `status_was != :handled` is always true ([895597ab5], [aa1895cc1]).
  - When you remove an enum value, handle the rows that still have it. Rails reads unknown values as nil ([1b4cc2ed3]).
- Write custom validations as methods (`validate :validate_name`), not blocks or lambdas (`validate { errors.add(...) }`).
- Assume saved data is valid. Old rows can only be invalid when a new or tightened validation made them so and no fix script corrected them. Don't add fixes or tests for invalid saved data unless you've checked that it exists in production.
- Only run validations when the attribute changes, with `if: :name_changed?`, so unchanged columns aren't revalidated on every change to unrelated columns.
  - For required attributes, use `if: -> { new_record? || name_changed? }`. A blank attribute on a new record doesn't count as changed, so `if: :name_changed?` skips the validation, and saving fails with a database NOT NULL error instead of a validation error.
- Guard validations and callbacks that use an association with `if: :post`. `belongs_to` adds a "must exist" error when the association is missing, but the other validations still run, and crash on the nil association.
- Remember that `!=`, `NOT IN`, and `where.not` don't match rows where the column is NULL. Add `OR col IS NULL` when those rows should match. Also, `where.not(a: 1, b: 2)` means NOT (a AND b), not (NOT a) AND (NOT b) ([65dbd89e2]).

## Database design

- Index new columns and tables for how they'll be queried: foreign keys, columns you search, filter, or sort by, and columns you query together. Think about the queries before you design the table.
- Don't add indexes blindly. Every index slows down writes and takes up space, so don't index columns nobody will search, and remove indexes that aren't used ([766113a44]).
- Be careful about indexing columns that change often, like counts, scores, and `last_*_at` timestamps. Writes to indexed columns are more expensive than writes to unindexed ones, because Postgres can't do a HOT update, and has to update every index on the table, not only the one for that column. This is most expensive on tables with many indexes, especially GIN indexes on arrays.
- Pick the right type of index. Use btree for exact matches, ranges, and sorting. Use GIN for arrays (`post_ids`, `other_names`) and `jsonb`, a `to_tsvector` GIN index for full-text search, and a trigram index (`gin_trgm_ops`) for wildcard searches on short text like names and URLs ([d84201273], [4066ee52b]).
- Don't put btree indexes on free-form text like comments, descriptions, or error messages. They don't help search it, and Postgres can't index values over about 2700 bytes, so long values fail to save ([6f3f92088]). Use a full-text index if the text needs to be searchable.
- Use partial indexes (`WHERE is_pending = true`) when queries only look at a small part of the table, like rows where a flag is set.
- Make expression indexes match the query exactly. An index on `name` doesn't help `lower(name) = ?`; you need an index on `lower(name)`.
- Put the columns you match exactly first in multi-column indexes. An index on `(a, b)` also works for queries on `a` alone, so don't add a separate index on `a`.
- Back uniqueness rules with a unique index, not only `validates :uniqueness`. Two requests can both pass the validation and save duplicates ([345a22216], [9efa52142]).
- Add a foreign key to every column that references another table (see [Migrations and deploys](#migrations-and-deploys) for how to add one safely).
- Use a `status` column instead of several boolean flags (`is_pending`, `is_deleted`, `is_banned`) for the states a record moves through. Flags allow impossible combinations, like pending and deleted at once, and each new state needs another column.
- Make columns NOT NULL with a default when they always have a value, especially booleans. Set enum defaults in the model instead (see [Models and database](#models-and-database)). A nullable boolean has three states, and queries forget about the third.
- Use real columns, not `jsonb`, for data you search, filter, sort, join on, or validate. Keep `jsonb` for extra data that's only read back as a whole.
- Use a join table for relationships that need their own data, foreign keys, or history. Arrays are fine for small lists like pool post IDs or other names, but Rails can't join on them easily.
- Give enums explicit integer values, and never renumber or reuse a value. The integers are what's stored in the database. Leave gaps between values (e.g. 0, 100, 200) so new values can go in between later.
- When you store new user data, decide who can see it, and handle it in `UserDeletion` so it's removed or anonymized when the user deletes their account.

## Migrations and deploys

Deploys are rolling restarts, so the new code will be running alongside the old code for a short time. New code reaches betabooru before migrations run, and migrations run before production is deployed. So new code must work before its migrations have run, and old code must keep working after they have.

- Don't use a new column in the same deploy that adds it. Add the column and `self.ignored_columns += [:col]` in one commit, and start using it in a later commit, after the migration has run in production ([cbaaf2694] → [133531bb5], [0001d6b55] → [b891b8015]).
  - On busy tables, deploy the `ignored_columns` line before the migration that adds the column. Migrations run before production is deployed, so otherwise the old code's cached `SELECT table.*` statements fail with "cached plan must not change result type" until the deploy.
- Drop columns in steps: stop using the column and add it to `ignored_columns`, deploy, then drop it in a later migration ([2dfec29da] → [7c63ac8db]).
- Rename columns in steps: add the new column, copy the data, switch the code over, then drop the old column.
- Keep schema changes on busy tables (posts, users, tags, media assets) in short migrations of their own. `ALTER TABLE` waits behind running queries for a lock, then blocks every query behind it.
- Don't write migrations that will lock busy tables for a long time.
  - Add and remove indexes with `algorithm: :concurrently` and `disable_ddl_transaction!`, so they don't lock the table. Use `if_exists:` or `if_not_exists:` too ([8ed2c4f0b]).
  - Use `add_not_null_constraint` from `MigrationHelpers` to make an existing column NOT NULL, not `change_column_null`, which locks the whole table while it scans it ([c72ee9edd], [d27cab65b]).
  - Add foreign keys with `deferrable: :deferred` and an index on the column. On large tables, add the key with `validate: false` and validate it in a separate migration ([5623b139a]).
- Don't use app models or classes in migrations. Use SQL, or define a small model inside the migration. Later changes to the app's classes break old migrations ([f6a96c632]).
- Put data backfills and fixes in `script/fixes/`, not in migrations. Make them dry-run by default, with `FIX=true` to actually write, and put the command to run in the commit message ([96085f17d]).
- Make migrations reversible. Use `change`, or `reversible` with an explicit `down` for raw SQL.
- Make migrations safe to rerun if they fail halfway through, and tell the user what to do if manual steps are needed ([c72ee9edd], [d27cab65b]).
- Commit the `db/structure.sql` generated by `bin/rails db:migrate` together with the migration. Don't edit it by hand ([a2690dcb4]).

## HTML

- Use ViewComponents (`app/components`) for reusable pieces of HTML, not partials or presenter classes (`app/presenters`).
- Use SimpleForm for forms.
  - Keep the user's input when a form fails validation. Re-render the form with the values as typed and the error shown ([f52003f12], [fbf96d111], [0f36a3152], [f942768ce]).
- Don't pass user input to `html_safe`, `raw`, or `innerHTML`. See [XSS, open redirects, and unsafe URLs](#xss-open-redirects-and-unsafe-urls).
- Don't use inline `<script>` tags or event handlers like `onclick=`. Put Javascript in `app/javascript`. The CSP blocks inline handlers, and inline scripts without a nonce.
- Use `href="#"` with `.prevent` or `preventDefault`, not `href="javascript:void(0)"`, which breaks the CSP ([cf1a82a3b]).
- Use semantic HTML: `<a href>` for navigation, `<button>` for actions, and `<label>` for form fields.
- Don't add `id`s to elements unless you have to. Use classes instead. IDs break in components that render more than once per page, and once they exist, it's hard to tell what Javascript, CSS, or userscripts depend on them. Use `namespace:` on forms to keep their field IDs unique ([e4096460e], [f7f72e29b], [804a2ef9a]).

## Javascript

- Add system tests for any Javascript functionality you add or change (see [Tests](#tests)).
- Use Alpine.js for client-side interactions. Avoid adding new jQuery code, though `$(...)` is fine for selecting and traversing the DOM.
- Keep logic out of Alpine attributes (`x-data`, `@click`, `:class`), and put it in `Alpine.data` components or magics. We use Alpine's CSP build, which can't evaluate arrow functions, `?.`, `new`, regexes, globals like `Danbooru.*`, or assignments to DOM properties, and doesn't support `x-html` ([28cdd0599], [975cf9609], [1fd18d470], [a90b4fba2], [bdd6ae766]).
- Test UI changes on mobile, including touch and swipe gestures ([64a8719e0], [f425fa7ce]).
- Test that errors are handled properly. Don't show `[object Object]` to the user ([6d62e3e48]).
  - Handle failures in every AJAX call: stop the spinner, re-enable the form, and show a readable error, including when the server can't be reached or returns an HTML error page ([22575ccb8], [683b68978], [e6b3cb317]).
  - Don't let an action start again while its request is still running. Disable the button or reuse the pending request, so double clicks and repeated keys don't create duplicates ([2ec726ce4]).
- Read user content from `data-*` attributes with `attr()` or `dataset`, not jQuery's `.data()`, which parses values that look like JSON, so `null` or `{"a": 1}` come back as objects ([b8ccdd722], [c5bcf477a]).
- Don't use newer JS features that old mobile browsers don't support, like regex lookbehinds ([1ff98b41a], [fb13ffdd9]). Syntax that old browsers can't parse breaks the entire Javascript bundle, not just one feature.
- In click handlers, use `this` or `e.currentTarget`, not `e.target`, which may be a child element inside the link ([095f8f444]).
- Let ctrl+click, middle click, and other modified clicks on links work normally. Only cancel plain left clicks, and check for them with `isModifiedClick` ([9d301b827], [4a7d2f337], [c4e47e46c], [1b540c4c2], [663b1a9b0]).
- Make keyboard shortcuts ignore keys pressed with ctrl, alt, or meta, so they don't override browser shortcuts ([a62eb7704]).
  - Bind shortcuts to the element they act on, like a dialog, editor, or video, not the whole page. Page-wide shortcuts fire for hidden elements and fight other handlers for the same key ([29082f2ce], [9c543c613]).
- Don't use selectors that user content might match (e.g. `a[rel~=next]` used for navigation). Check that DText and the user-written HTML in notes can't produce matching elements ([5b61bbd1c]).

## CSS

- Use the Tailwind-style utility classes in `app/javascript/src/styles/common/utilities.css` to style HTML, like `flex items-center gap-2`, not new CSS rules. They use the same names as Tailwind, so the Tailwind docs explain what each one does.
- Don't add new CSS rules unless you can't do it with utilities. Global rules are hard to maintain, because it's hard to tell where they're used and what will break if they change. Put a component's CSS in the `.css` file next to the component.
- Don't add new utility classes unless the existing ones can't do what you need. If you do add a utility class, give it the same name and behavior as the Tailwind class.
- Use the color variables from `040_colors.css` (`var(--link-color)`), never hardcoded colors, so every theme works. If you add a new variable, define it for each theme, and check your change in dark mode ([8dca5cd8e]).
- Pick the media query by what the style depends on, and check your change on a narrow screen:
  - `sm:` and `md:` (`width <= 660px` and `width >= 660px`) for layouts that depend on how much space there is.
  - `pointer-coarse:` (`pointer: coarse`) for making things big enough to tap. It includes tablets, which are too wide for `sm:`.
  - `hover: hover` or `hover: none` for things that only work or only show on hover.
- Use the Tailwind-style spacing classes for padding, margins, and sizes, not made-up values. When you have to write CSS, use `rem` units in multiples of `0.25rem`.
- Don't nest rules under a list of selectors with different specificities, like `a, input[type="submit"] { &.button { ... } }`. Nested rules get the specificity of the most specific selector in the list, so they can override rules you didn't expect. Write the selectors out in full instead.
- Use `/* */` for comments, not `//`, which makes the browser ignore the rule after it.
- Avoid inline `style=` attributes.

## Background jobs

- Don't do slow work like HTTP requests, processing files, or large database updates during a web request. It ties up a worker thread, and enough slow requests at once make the site unresponsive. Move the work to a background job when you can. When the user needs the result right away and a job won't work, keep it fast and give it a short timeout.
- Set the job's priority with `queue_with_priority`, relative to the existing jobs listed in `ApplicationJob`. Work users are waiting on, like uploads, goes first; maintenance goes last.
- Override `job_timeout` with a realistic limit. The default is 24 hours ([7a1f08b95]).
- Retry temporary errors, like network timeouts, with `retry_on ... wait: :polynomially_longer, attempts: N`. GoodJob doesn't retry other errors automatically ([ad2e003d7], [6bd77d983]).
- Avoid long-running jobs. Redeploying the site kills jobs that are still running, so split large work into smaller jobs.
- Avoid scheduling jobs to run far in the future. The job runs against whatever code is deployed at the time, so if its arguments or the methods it calls have changed by then, it fails.
- When you change a job's arguments, keep accepting the old ones for one deploy, and give new arguments defaults. Old servers keep queueing jobs with the old arguments during the restart. To remove a job, stop queueing it first, and delete the class in a later deploy.
- Make jobs safe to retry or run twice. A retried job may find its work half done.
- Pass records or IDs to jobs, not large amounts of data.
- Pass the acting user to the job when it matters. Jobs run as `User.system`, not as the user who queued them.
- The record may change by the time the job runs. Don't assume that it hasn't been edited or deleted. Re-check the record's state when the job starts, and anything else it depends on, like the posts in a pool ([e05d8d173]).
- Save the failure when a job fails, so records don't get stuck in a "processing" state. Make sure this works even when the error itself is huge or saving it fails ([6f3f92088], [9430e6505], [c584ca5b1], [87a00a118]).
- Add `ApplicationMetrics` counters for new background processes and external services, so you can see when they fail.

## Files, HTTP, and external commands

- Make all HTTP requests through `Danbooru::Http`, and fetch user-supplied URLs with `Danbooru::Http.external`. See [SSRF and outgoing requests](#ssrf-and-outgoing-requests).
- Give every external command and HTTP request a timeout, and make sure each step of a multi-step process gets the right one ([d972b0b32], [7a1f08b95]).
- Don't fork child processes. The app is multithreaded, and forking a multithreaded process can deadlock the child. Run programs with `ExternalCommand`, which uses `Process.spawn` ([777893bb9]).
  - In code that runs after a fork anyway (like Puma workers or parallel tests), don't close or delete resources the parent process still uses ([520f54d77], [d2018b04e]).
  - Use `wait_for_fork` with a timeout in tests that wait on forked processes, so a hung child doesn't hang the whole run ([777893bb9]).
- Check the status and content type of external API responses before parsing them. Deleted posts, 429s, and HTML error pages are common ([be721db44], [bdb08b780], [00531dd2c]).
- Give every cache entry an expiry, and don't push it back every time the entry is read ([442515029], [3af352c76]).
- Don't cache temporary errors like 429s, or fallback values as if they were real results. Do cache slow failures like timeouts, so every page load doesn't hit them again ([d281252e4], [f85eef9bc], [f0a5dc35f], [2e0ad42ec]).
- Include every input that changes the result in the cache key, like the user or their level, or the body of a POST request ([3284196e7]).
- Keep values that change on every call, like tokens or credentials, out of cache keys ([a36ae3984]).
- Change the cache key when you change the format of a cached value. Old and new code share the cache during a deploy, and old entries stay until they expire.
- Close files you open. Use the block form of `File.open` and similar methods ([79923344d], [cbc3b4877], [570d6a9d0]).
- Write files to a temp path and then rename them into place, so readers never see a half-written file ([42afe48d9]).
- Delete temp files when an error happens partway through, not only on success ([55e84426b]).

## Tests

- Test the unhappy paths. Test that users who shouldn't have access are denied, and test hostile input: huge, deeply nested, empty, multi-line, Unicode, and special characters.
- Test visible behavior and the interfaces at the edges, like controller endpoints or a class's public interface. Don't test implementation details, like the number of queries a page does. Those tests break when you refactor without catching real bugs.
  - Don't write tests that only check whether a method calls, or doesn't call, another method, like `Post.any_instance.expects(:update_iqdb).never` or `assert_called`. Test the result the user or caller sees instead: the record that was saved, the response, the job that was queued, or the file that was written.
- Prefer functional tests (`test/functional`) over unit tests when you can. They test the whole request from end to end, and they define the behavior users actually see.
- Write unit tests (`test/unit`) for a class's public interface, not for internal methods that only the class itself uses.
- Test model validations in unit tests (`test/unit`), including the error message for each invalid value.
- Add system tests (`test/system`) for any Javascript functionality. Functional and unit tests don't run Javascript.
  - Start each system test class with `run_in :chromium, :firefox, :webkit`, so the tests run in all three browsers. Only use one browser (`run_in :webkit`, `run_in :chromium, **MOBILE`) for tests of behavior specific to that browser.
  - Run one file with `bin/rails test test/system/<file>`, or in one browser with `bin/rails test:system:firefox TEST=test/system/<file>`. `bin/rails test:system` always runs every system test, even if you give it a file.
- Use one test file per class, e.g. `test/unit/artist_test.rb` for `Artist` and `test/functional/artists_controller_test.rb` for `ArtistsController`, and one system test file per page or component.
  - Put new tests in the existing `context` for the feature they test, next to related tests, not at the top level of the file or in a new test class of their own.
- When you remove a feature, remove its tests. Don't add tests that check removed code stays gone.
- Keep tests simple. Avoid loops and layers of abstraction, and repeat the same assertions when needed. Only add a new assertion helper if it will be used in many places, not just a few.
- Check that a new test fails without your change. Revert the fix or invert the condition, and run it again.
- Give every test a unique name, and every test class the name of its file. Minitest silently replaces a test with a later one of the same name, even one in another file that reuses the class name ([41c88a7fd], [acf726855]).
- Don't delete or skip a failing test because you can't fix it.
- Test known bugs with `should_when_fixed "... (#issue)"`, not by asserting the wrong output as if it were right, or with `should_eventually`, which never runs. The test skips while the bug is there, and fails once it's fixed, so whoever fixes it updates the test ([2b40681c7]).
- Test with real data: real files, real URLs, and the real programs. Don't stub responses or generate fake inputs to reproduce a case you've never seen for real, because a faked test only proves that the fake works. If you can't find a real example, leave the test out. Stubbing a small, necessary request is fine.
- Keep tests in proportion to the bug. Don't add a complicated, slow, or flaky test, like one with real threads, spawned processes, or timing, just to prove one bug. If no simple, reliable test can reproduce it, leave the test out and say why in the commit message.
- Use FactoryBot (`create(:user)`) to create records in tests.
- Keep tests fast. Don't create large numbers of records, and avoid slow work like reading files or hashing passwords in factory methods ([9db78c4ed], [4fdef8393]).
- Keep files in `test/files` small, and note where each one came from in the folder's `README.md`. Files are stored in the git history forever even if they're removed from git.
- Don't hardcode record IDs, because parallel tests collide. Make sure random Faker values pass validations, like public IPs for IP bans ([d1caa7d66], [e38c959da]).
- Use `travel_to` instead of depending on the current date or time zone ([9ab799ef3]).
- Don't memoize stubbed objects at the class level. They leak into later tests and cause random failures ([f08f57907]).
- Test post search metatags in combination, not only one at a time. An order plus `random:`, `ordfav:` plus other metatags, duplicates, and `or` can fail when each works alone ([174c8e006], [9867514a7], [659f8a6e9]).

## Source extractors

Read [app/logical/source/README.md](app/logical/source/README.md) before changing URL parsers or extractors in `app/logical/source`, or their tests. It has the rules for writing them.

## DText parser

The DText parser is a C++ Ruby extension in `lib/dtext_rb`, generated from a Ragel grammar. See [lib/dtext_rb/README.md](lib/dtext_rb/README.md) for how to build and test it.

- Edit `dtext.cpp.rl`, not the generated `dtext.cpp`. Rebuild with `bin/rake compile` and run `bin/rake test` in `lib/dtext_rb` after every change.
- Keep existing DText working. There are millions of comments, forum posts, and wiki pages written in it. Test every change to the grammar or pattern rules against a dump of all DText on the site with `lib/dtext_rb/bin/compare-dtext`, and make sure the amount of changed output is acceptable.
- Build with `DTEXT_DEBUG=true` when you change C++ code. It turns on the undefined behavior and leak sanitizers and the standard library debug checks.
- Don't write rules that scan ahead looking for a closing tag, then backtrack when they don't find one. Many unclosed tags make parsing quadratic.
  - Test large amounts of repeated unclosed tags, and check `bin/rake bench` ([3ebff34b4], [8ece9bcc5], [fc95d7585], [ea6d799de]).
  - Test long runs between other text too (`"a" + " " * n + "b"`), not only on their own. A run that fills the whole input can take a different, fast path.
  - Watch out for Ragel's `space` class. It also matches `\r`, `\v`, and `\f`, which DText's `ws` doesn't, so a rule using `space*` can read through text that other rules split into many tokens.
  - Build with `DTEXT_COUNT_WORK=true` and check that `DText.work` per byte stays the same as these inputs grow. It counts the parser's work exactly, so superlinear growth shows up even at a few KB (see [lib/dtext_rb/README.md](lib/dtext_rb/README.md)).
- Reset the match marks (`c1`, `c2`, and so on) for optional parts of a token. Otherwise they keep positions from an earlier failed match ([692355592]).
- Don't use recursion on user input.
- Use a nesting limit when parsing HTML. Deeply nested HTML is slow or crashes the code that processes it afterwards ([1682ad927], [a889cc6a6]).
- Escape everything you output with `append_html_escaped` or `append_uri_escaped`, and be careful when classifying links as internal or external ([6d99f50ee]).
- Don't raise Ruby exceptions (`rb_raise`, `StringValue`, `Check_Type`) while C++ objects are alive. Ruby exceptions use `longjmp`, which skips C++ destructors and leaks memory. Raise C++ exceptions as Ruby exceptions only after the C++ stack has unwound, like `rescue` in `rb_dtext.cpp` does ([67bfecd74]).
- Keep the input checks in `rb_dtext.cpp`. The parser assumes the input is valid UTF-8 with no null bytes, because it uses null bytes to mark the start and end of the text.
- Keep per-call work small. DText runs on almost every page, so converting large Ruby objects to C++ on every call adds up ([4d807c399]).

## Security

Security bugs we've fixed before. To report a vulnerability, see [SECURITY.md](SECURITY.md).

### Authorization and visibility

- Use `authorize` and `permitted_attributes` in every controller action to check that the current user has permission to perform the action (see `app/controllers/README.md`).
- Use `visible` in both `index` and `show` actions to check that the user can view the item ([37b43a702], [b8aa223ec], [28d2753c5], [16d27c0c0]).
- Use `permitted_attributes_for_create` or `permitted_attributes_for_update` to allowlist which attributes the user can set. Don't include attributes that users shouldn't set, like owner, level, status, or another record's ID ([8df1496d2], [a16b91e2b], [3da90ca25]).
- Check saved values in policies (`is_deleted_was`), not new ones. Some controllers assign the request's attributes before calling `authorize`, so the policy sees the value the user is trying to set ([551f29b7e]).
- Check `unbanned?` in policies for write actions, not only the user's level. Banned users below Moderator keep their level, and should only be able to change things that affect themselves ([89bffbe87], [105553a1d], [6c6931399], [2537145b0], [954370be6]).
- Check the parent record in policies when creating child records, not only the child (e.g. check that the user has permission to view or edit the post when creating comments, notes, flags, etc.). In views, call `policy(Model.new(post: post))`, not `policy(Model)` ([37b43a702], [25978ca75], [835cc23f6]).
- Hide child records whose parent the user can't see, like BURs in private forum topics, or the replaced files of hidden posts ([03f1c9cb3], [a0638daf1]).
- Check that the user has permission to update every record you change as a side effect (metatags, callbacks, bulk actions) ([9282fd968]).
- When a param or metatag names records to change, accept only exact IDs or names, not ranges, wildcards, or searches, so an edit can't act on records the user never named ([66378d7f7], [9ac71b136]).
- Hide soft-deleted records on every path that can reach them, not only the index: show pages, the API, votes, quotes and replies, metatags, and DText links ([7f8a6adb0], [ccb38a5bc], [20cc2cd18], [d5ae2b1bc]).
- Scope records loaded by ID params other than `:id` (`version_id`, `respond_to_id`) through the parent, e.g. `@artist.versions.find(...)`, or authorize them separately. Don't use a global `Model.find` ([c46b31aa9], [4eb0a6413]).
- Check the right level for admin, mod, and owner-only features, and hide staff-only info in the API too ([bab611d78]).
- Don't let staff see or change private data of users at their own level or higher ([87ac52578], [c795ba054]).
- Don't let edits to another user's content trigger actions as that user, like sending mention dmails as the author ([c8debfb81], [b5d602836]).

### Info leaks through the API and search

- Don't forget to hide content everywhere it appears. Check the API, the HTML, `<meta>` and `og:image` tags, `data-*` attributes, Atom feeds, sitemaps, version histories, `dtext_links`, thumbnails on other pages, and BigQuery dumps ([9893dc173], [efc5487dd], [f0a573e1e], [34c3df78d], [4320e2ef7], [b169d60f6]).
  - Hide the same things in the API as in the HTML. Check `api_attributes` and `respond_with(..., methods: ...)` when you expose attributes or methods ([3efac206a], [146222286]).
- Don't accidentally leak hidden data.
  - Don't leak hidden data in exceptions. Only show users the messages of known exception types. `NoMethodError` messages can include a whole `User` or `Post`, and database errors can include other users' data ([7bed81812], [b695c4ccb], [d053e135a], [80e0ae6a3]).
  - Don't leak private details (IPs, private reasons, private topic titles) in public ModAction descriptions. Add the category to `ModAction::MOD_ONLY_CATEGORIES` instead of filtering the text in `serializable_hash`, which `only=` gets around ([6c6916578], [3d03de1c5], [a8799b1ae]).
  - Don't leak the number of records the user can't see in counts and aggregates (`*_count`, `has_*`, reports that group or aggregate records) ([899798431], [a442658f8], [9e86282f0], [bc4b7c4fb]).
  - Don't send notifications (dmails, mentions) with content the recipient can't see ([c7a47cadf]).
  - Don't allow hidden data to be inferred through searches, such as by partial matches on hidden attributes (`_like`, `_regex`, wildcards, ranges) that allow them to be found one character at a time ([db60981eb], [8ce870da5], [dedd509dd]), or by allowing searches on private attributes (`creator_id`, `user_id`, `ip_addr`, etc.) that can be used to infer hidden data, e.g. who flagged a post ([b46400bac], [899798431], [a442658f8]).
  - Don't reveal hidden data or whether it exists, like an account, an email address, or a private forum topic, through differences in error messages, HTTP responses, rate limits, or response time. Authorize before looking up the hidden data ([fa39094da], [92c5f9a64], [1af7bf6fb]).
    - Look up parent records through `visible`, like `ForumTopic.visible(user).find(...)`, so a hidden record gives the same response as one that doesn't exist.

### XSS, open redirects, and unsafe URLs

- Don't allow XSS in HTML. Don't pass user data to `html_safe`, `raw`, `<%==`, `.js.erb` responses, `x-html`, `innerHTML`, or jQuery's `.html()` ([37e13e1b5], [02c7c90a8], [0e7349ca4], [c1371eb0a], [fce8dcc97]).
  - Don't let user input add attributes or event handlers like `onclick=` to tags.
- Don't allow XSS in links. Don't allow user-controlled URLs (e.g. `javascript://<host>/%0Aalert(1)`) in `href` or `src` attributes. Use `local_path` from `ApplicationController` or don't take a URL param at all ([b35d108df], [5465c20cb], [0f768d144]).
  - Don't pass raw request params to `url_for` or `link_to`. Rails treats `protocol`, `host`, and `script_name` as URL options, which gives the user control of the link ([f461b0996], [84a0a89f4]).
- Don't allow open redirects. Don't allow user-controlled URLs in `redirect_to`.
- Don't relax the CSP in `config/initializers/content_security_policy.rb` without a good reason ([e0f459e26]). Any allowed host can log users' IPs, or be used to exfiltrate data through HTTP requests. This includes `img-src`, `style-src`, `font-src`, and `connect-src`.

### Code injection and unsafe deserialization

- Don't call `send`, `public_send`, `constantize`, or `render` with user input. Write out the allowed calls instead (`type == "current" ? current : previous`), so it's obvious at the call site that nothing else can be called, even if the input was checked earlier ([c944ba4f8], [90b2a2c4f]).
- Don't deserialize untrusted data with `Marshal` or `YAML.load`. Use `YAML.safe_load` if you must, and cache plain strings and hashes, not Ruby objects ([42fb81ffd]).

### Authentication, sessions, and 2FA

- Require reauthentication (`requires_reauthentication only: [...]` in the controller) before sensitive account actions like changing emails or passwords, deactivating the account, viewing API keys, enabling 2FA, etc, and before staff actions that a hijacked session could abuse, like banning, promoting, or demoting users. Logging in doesn't count as reauthentication ([b0f4d573c], [5a7966336], [9fb2e4911], [111a24184], [b59586203]).
- Don't add `skip_before_action :verify_authenticity_token` ([f1e31868d]).
- Rate limit sensitive account actions like login and 2FA attempts, including on reauthentication paths ([d72623abd]).
  - Give every endpoint that checks a password, code, or token a strict rate limit of its own, not the default write limit, and check only one guess per request ([f54635b8a], [6f9bcf23a]).
- Bind tokens, signed links, and sessions to the user, session, and current email or password, so they stop working when any of those change ([e3ee3b1cd], [7ad1b8717], [9548dad16], [d7cdd3f19], [18503fcf0]).
- Build tokens with `signed_id`, `MessageVerifier`, or `generate_token_for`, not from guessable or private data ([73219f38c]).
- Compare secrets and signatures with `ActiveSupport::SecurityUtils.secure_compare`, not `==` ([a029b71ce], [73219f38c]).
- Don't change a user's account from a link without `authorize`, unless the link is signed with a real secret ([e25c00ef5]).
- Record sensitive actions performed by users, like logins and password, email, or 2FA changes, as a `UserEvent`.
- Record sensitive actions performed by moderators with `ModAction.log`.

### Denial of service

- Cap how many items searches and params accept (space-separated terms, URLs, IDs) ([19bbc165d], [2f37b8773], [a219ab393], [a54c15e47], [72d00b7fd], [8f97937dc], [73478613f]).
- Lower the page size limit on pages where each row is expensive to render, like long DText or version diffs. The default of 1000 is too many ([24ea0921e], [802229065]).
- Cap how much output a short input can expand into, like a DText message repeating the same embed hundreds of times, or a URL param with no length limit that's embedded in the page many times ([8d986e4f7]).
- Rate limit write endpoints and expensive or abusable read endpoints. Writes get the default `rate_limit_for_write` from `ApplicationPolicy`, and reads aren't limited, so add `rate_limit_for_<action>` to the policy for writes that need a stricter limit and for reads that need one. Don't rate limit heavily viewed pages, because checking a rate limit needs a database write ([86f88ac72]).
  - Don't key a rate limit on something the client can reset for free, like a new session or an invalid cookie. Otherwise every request gets a fresh limit ([1c112c0ea], [68339081b]).
- Rate limit anything that sends email by the recipient's account, not only by IP, so it can't be used to flood someone's inbox from many IPs. Keep the limit silent, so it doesn't reveal whether the address exists ([8c1ea77fb], [e74afa017]).
- Don't allow anonymous users to use write endpoints, unless they need them, like for logging in.
- Don't write quadratic algorithms or regexes on user text (diffs, DText, tag lists). Watch for nested quantifiers and backtracking, and test with very large or deeply nested input ([f3abe1db5], [3ebff34b4], [2f3d49112], [ee072e323], [4029dfd8e], [fc2242849], [20c42ce8d]).
- Don't make an outbound request or query for each user-supplied item ([2f37b8773]).
- Escape user input with `Regexp.escape` before building a regex from it ([3949338b9]).
- Cap loops and parsing over user input in Ruby. The database statement timeout doesn't cover them.
- Reject huge URLs or input before parsing them, or cut them to the longest length that could matter ([bda798258], [b13086a63]).

### SSRF and outgoing requests

- Use `Danbooru::Http.external` (or anything built on it, like extractors' `http`) for user-controlled URLs, including redirects and side requests like fetching the file size. It blocks local IPs with `public_only` / `ValidatingSocket`. `Danbooru::Http.new` and `Danbooru::Http.internal` don't block anything ([a2de525b4], [2f17082e7], [99221e402]).
- Never use `Net::HTTP`, `open-uri`, or other HTTP clients directly. When using non-HTTP network clients (`Net::SMTP`, `Resolv`, sockets), resolve the IP, check `Danbooru::IpAddress#prohibited_for_outgoing?`, then connect to that IP to prevent DNS rebinding ([a2de525b4], [73625ec1c]).
- Limit response sizes on every request, not only media downloads ([439d389b5], [5ad06a403]).
- Pass user input to extractor API URLs as escaped `params:`, not with string interpolation ([00d7c1912]).

### Files, media, and external commands

- Run programs on uploaded files with `ExternalCommand.run`, not `system`, backticks, `Open3`, or `spawn`. It splits the command string with `shellsplit` (no shell), so `.shellescape` every interpolated value. Pass the files the command needs in `read:`/`write:`, and add a `PROFILES` entry for new programs ([1c2545c37], [bd24db65e]).
- Use `File.open`, never `Kernel.open` or backticks, with user data ([9b8d3ac4e]).
- Don't trust file extensions, sizes, or archive contents. Check that contents match the extension, and watch for nested archives, hardlinks, and path traversal ([e54fdf3a9], [5eb147058], [5ad06a403]).
- Restrict programs to the expected file format. Format auto-detection can make them read other files (ffmpeg concat playlists) or formats we don't support (libarchive reading tar as zip) ([da6fa4b7e], [5eb147058]).
- Limit the size of metadata, frames, and decompressed data ([245602601]).
- Decode untrusted files with native libraries in a sandboxed helper script run by `ExternalCommand.run_script`, not in the Rails process. Validate the helper's output too, since a compromised helper can print anything ([cb48619bc], [0b2fd85fa]).

### Caching

- Don't publicly cache responses (e.g. `expires_in ..., public: true`) if they depend on the current user, their level, or their settings (safe mode, blacklist, hidden posts). `skip_session_if_publicly_cached` only drops the session cookie, it doesn't make the content safe to share ([cb63d16a2], [a63662302]).
- Don't publicly cache error pages, or fallback results from timeouts that depend on the user's level ([a49425e0c], [6f2e0a00d]).

### Secrets and logging

- Keep private user data (IPs, API keys, email addresses) out of emails, logs, and metrics unless it's needed ([a6844e9c3], [6c9f5809b]).
- Don't log secrets or put them in exception messages. Filter new secrets in `config.filter_parameters`, and hide them from `inspect` ([790d585b6]).
- Don't hardcode keys in config defaults ([e25c00ef5]).
- Send API keys to other sites in headers or POST bodies, not in URL query strings, which end up in logs ([9fe61fd9e], [ea32361ed]).
- Don't pass the Rails environment to child processes. `ExternalCommand` only passes `ExternalCommand::ENVIRONMENT` ([fb5fb418c]).
- Restrict Unix sockets and files with sensitive data to the owner ([10a129f53]).

### Build and CI

- Don't check out and run fork code with secrets or write access in workflows triggered by pull requests from forks (`pull_request_target`, `workflow_run`).
- Don't reuse caches written by untrusted builds in images that get deployed.
- Pin base images and verify checksums of downloaded files in Dockerfiles.

## Further reading

- [strong_migrations checks](https://github.com/ankane/strong_migrations#checks): unsafe Postgres migrations and how to do them safely.
- [GitLab: Avoiding downtime in migrations](https://docs.gitlab.com/development/database/avoiding_downtime_in_migrations/): how to drop, rename, and change columns step by step.
- [GitLab: Multi-version compatibility](https://docs.gitlab.com/development/multi_version_compatibility/): why old and new code running side by side matters.
- [Rails Security Guide](https://guides.rubyonrails.org/security.html)
- [OWASP Ruby on Rails Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Ruby_on_Rails_Cheat_Sheet.html)

<!-- Commit links -->

[2f37b8773]: https://github.com/danbooru/danbooru/commit/2f37b8773
[bda798258]: https://github.com/danbooru/danbooru/commit/bda798258
[361936d5b]: https://github.com/danbooru/danbooru/commit/361936d5b
[eca4eac5e]: https://github.com/danbooru/danbooru/commit/eca4eac5e
[92e4635af]: https://github.com/danbooru/danbooru/commit/92e4635af
[e18055917]: https://github.com/danbooru/danbooru/commit/e18055917
[9d301b827]: https://github.com/danbooru/danbooru/commit/9d301b827
[584940b12]: https://github.com/danbooru/danbooru/commit/584940b12
[19ada3939]: https://github.com/danbooru/danbooru/commit/19ada3939
[027637401]: https://github.com/danbooru/danbooru/commit/027637401
[3f35a9ab6]: https://github.com/danbooru/danbooru/commit/3f35a9ab6
[127e4e385]: https://github.com/danbooru/danbooru/commit/127e4e385
[4c55c809b]: https://github.com/danbooru/danbooru/commit/4c55c809b
[432b3e19a]: https://github.com/danbooru/danbooru/commit/432b3e19a
[d73895312]: https://github.com/danbooru/danbooru/commit/d73895312
[2b8767d7f]: https://github.com/danbooru/danbooru/commit/2b8767d7f
[3414d27c7]: https://github.com/danbooru/danbooru/commit/3414d27c7
[a1d4408c2]: https://github.com/danbooru/danbooru/commit/a1d4408c2
[627e8e101]: https://github.com/danbooru/danbooru/commit/627e8e101
[ece0b1b17]: https://github.com/danbooru/danbooru/commit/ece0b1b17
[7a7bebd02]: https://github.com/danbooru/danbooru/commit/7a7bebd02
[ad22e42e6]: https://github.com/danbooru/danbooru/commit/ad22e42e6
[be27423af]: https://github.com/danbooru/danbooru/commit/be27423af
[3691404a8]: https://github.com/danbooru/danbooru/commit/3691404a8
[cf4b86950]: https://github.com/danbooru/danbooru/commit/cf4b86950
[a139d31c1]: https://github.com/danbooru/danbooru/commit/a139d31c1
[057125161]: https://github.com/danbooru/danbooru/commit/057125161
[db7623feb]: https://github.com/danbooru/danbooru/commit/db7623feb
[21c0d55aa]: https://github.com/danbooru/danbooru/commit/21c0d55aa
[cac1b93fa]: https://github.com/danbooru/danbooru/commit/cac1b93fa
[03abbd068]: https://github.com/danbooru/danbooru/commit/03abbd068
[6966b74e1]: https://github.com/danbooru/danbooru/commit/6966b74e1
[d9dc84325]: https://github.com/danbooru/danbooru/commit/d9dc84325
[8813970ed]: https://github.com/danbooru/danbooru/commit/8813970ed
[43a8adbde]: https://github.com/danbooru/danbooru/commit/43a8adbde
[b48161783]: https://github.com/danbooru/danbooru/commit/b48161783
[396590321]: https://github.com/danbooru/danbooru/commit/396590321
[999f050dd]: https://github.com/danbooru/danbooru/commit/999f050dd
[3069db2e5]: https://github.com/danbooru/danbooru/commit/3069db2e5
[0ef8e2dc8]: https://github.com/danbooru/danbooru/commit/0ef8e2dc8
[990bc2345]: https://github.com/danbooru/danbooru/commit/990bc2345
[cecb0990e]: https://github.com/danbooru/danbooru/commit/cecb0990e
[1292e7393]: https://github.com/danbooru/danbooru/commit/1292e7393
[35dfc704b]: https://github.com/danbooru/danbooru/commit/35dfc704b
[99a1a408c]: https://github.com/danbooru/danbooru/commit/99a1a408c
[43e84a043]: https://github.com/danbooru/danbooru/commit/43e84a043
[08a784f78]: https://github.com/danbooru/danbooru/commit/08a784f78
[788c372cd]: https://github.com/danbooru/danbooru/commit/788c372cd
[b7a1747cd]: https://github.com/danbooru/danbooru/commit/b7a1747cd
[65dbfcf55]: https://github.com/danbooru/danbooru/commit/65dbfcf55
[3312030ce]: https://github.com/danbooru/danbooru/commit/3312030ce
[814947b33]: https://github.com/danbooru/danbooru/commit/814947b33
[4e1a8cda9]: https://github.com/danbooru/danbooru/commit/4e1a8cda9
[82c08c9fa]: https://github.com/danbooru/danbooru/commit/82c08c9fa
[5f56d9cd8]: https://github.com/danbooru/danbooru/commit/5f56d9cd8
[0d69c0324]: https://github.com/danbooru/danbooru/commit/0d69c0324
[87115a479]: https://github.com/danbooru/danbooru/commit/87115a479
[a653513e0]: https://github.com/danbooru/danbooru/commit/a653513e0
[0006b76c4]: https://github.com/danbooru/danbooru/commit/0006b76c4
[fb91bbc6c]: https://github.com/danbooru/danbooru/commit/fb91bbc6c
[7726e85e3]: https://github.com/danbooru/danbooru/commit/7726e85e3
[96a468b51]: https://github.com/danbooru/danbooru/commit/96a468b51
[c2da8e485]: https://github.com/danbooru/danbooru/commit/c2da8e485
[de6f386e9]: https://github.com/danbooru/danbooru/commit/de6f386e9
[808fe0411]: https://github.com/danbooru/danbooru/commit/808fe0411
[a0638daf1]: https://github.com/danbooru/danbooru/commit/a0638daf1
[31b58e17b]: https://github.com/danbooru/danbooru/commit/31b58e17b
[80e115b60]: https://github.com/danbooru/danbooru/commit/80e115b60
[06e12973e]: https://github.com/danbooru/danbooru/commit/06e12973e
[ce0550569]: https://github.com/danbooru/danbooru/commit/ce0550569
[010008eab]: https://github.com/danbooru/danbooru/commit/010008eab
[07921d2c8]: https://github.com/danbooru/danbooru/commit/07921d2c8
[99416d47b]: https://github.com/danbooru/danbooru/commit/99416d47b
[d34592650]: https://github.com/danbooru/danbooru/commit/d34592650
[5f6fc9f3e]: https://github.com/danbooru/danbooru/commit/5f6fc9f3e
[9ab799ef3]: https://github.com/danbooru/danbooru/commit/9ab799ef3
[5baeb3eec]: https://github.com/danbooru/danbooru/commit/5baeb3eec
[69facb22b]: https://github.com/danbooru/danbooru/commit/69facb22b
[1ec02dbe4]: https://github.com/danbooru/danbooru/commit/1ec02dbe4
[e8b92781c]: https://github.com/danbooru/danbooru/commit/e8b92781c
[0d03e7c5c]: https://github.com/danbooru/danbooru/commit/0d03e7c5c
[0b3d95c73]: https://github.com/danbooru/danbooru/commit/0b3d95c73
[1d5bb39cc]: https://github.com/danbooru/danbooru/commit/1d5bb39cc
[463e6d7b4]: https://github.com/danbooru/danbooru/commit/463e6d7b4
[b27f98dc5]: https://github.com/danbooru/danbooru/commit/b27f98dc5
[8fff3315f]: https://github.com/danbooru/danbooru/commit/8fff3315f
[88d14b30e]: https://github.com/danbooru/danbooru/commit/88d14b30e
[4b635628c]: https://github.com/danbooru/danbooru/commit/4b635628c
[bb5f29111]: https://github.com/danbooru/danbooru/commit/bb5f29111
[160829d26]: https://github.com/danbooru/danbooru/commit/160829d26
[feb3ec075]: https://github.com/danbooru/danbooru/commit/feb3ec075
[02122343c]: https://github.com/danbooru/danbooru/commit/02122343c
[3dc854c0c]: https://github.com/danbooru/danbooru/commit/3dc854c0c
[d74eda2b9]: https://github.com/danbooru/danbooru/commit/d74eda2b9
[6ad774b93]: https://github.com/danbooru/danbooru/commit/6ad774b93
[57c4d2a54]: https://github.com/danbooru/danbooru/commit/57c4d2a54
[5ea61c692]: https://github.com/danbooru/danbooru/commit/5ea61c692
[ad3f3fdce]: https://github.com/danbooru/danbooru/commit/ad3f3fdce
[638696235]: https://github.com/danbooru/danbooru/commit/638696235
[49d18e64e]: https://github.com/danbooru/danbooru/commit/49d18e64e
[120434bb9]: https://github.com/danbooru/danbooru/commit/120434bb9
[d76d54369]: https://github.com/danbooru/danbooru/commit/d76d54369
[dcefb842d]: https://github.com/danbooru/danbooru/commit/dcefb842d
[e5b2adc37]: https://github.com/danbooru/danbooru/commit/e5b2adc37
[461da6505]: https://github.com/danbooru/danbooru/commit/461da6505
[1183341a4]: https://github.com/danbooru/danbooru/commit/1183341a4
[6fdc41a1b]: https://github.com/danbooru/danbooru/commit/6fdc41a1b
[365e04b5f]: https://github.com/danbooru/danbooru/commit/365e04b5f
[fde15d979]: https://github.com/danbooru/danbooru/commit/fde15d979
[7a24d08bb]: https://github.com/danbooru/danbooru/commit/7a24d08bb
[aeb5edaff]: https://github.com/danbooru/danbooru/commit/aeb5edaff
[58e471948]: https://github.com/danbooru/danbooru/commit/58e471948
[02ba1e37b]: https://github.com/danbooru/danbooru/commit/02ba1e37b
[c3f834f79]: https://github.com/danbooru/danbooru/commit/c3f834f79
[46027e9eb]: https://github.com/danbooru/danbooru/commit/46027e9eb
[65dbd89e2]: https://github.com/danbooru/danbooru/commit/65dbd89e2
[766113a44]: https://github.com/danbooru/danbooru/commit/766113a44
[d84201273]: https://github.com/danbooru/danbooru/commit/d84201273
[4066ee52b]: https://github.com/danbooru/danbooru/commit/4066ee52b
[6f3f92088]: https://github.com/danbooru/danbooru/commit/6f3f92088
[345a22216]: https://github.com/danbooru/danbooru/commit/345a22216
[9efa52142]: https://github.com/danbooru/danbooru/commit/9efa52142
[cbaaf2694]: https://github.com/danbooru/danbooru/commit/cbaaf2694
[133531bb5]: https://github.com/danbooru/danbooru/commit/133531bb5
[0001d6b55]: https://github.com/danbooru/danbooru/commit/0001d6b55
[b891b8015]: https://github.com/danbooru/danbooru/commit/b891b8015
[2dfec29da]: https://github.com/danbooru/danbooru/commit/2dfec29da
[7c63ac8db]: https://github.com/danbooru/danbooru/commit/7c63ac8db
[8ed2c4f0b]: https://github.com/danbooru/danbooru/commit/8ed2c4f0b
[c72ee9edd]: https://github.com/danbooru/danbooru/commit/c72ee9edd
[d27cab65b]: https://github.com/danbooru/danbooru/commit/d27cab65b
[5623b139a]: https://github.com/danbooru/danbooru/commit/5623b139a
[96085f17d]: https://github.com/danbooru/danbooru/commit/96085f17d
[f6a96c632]: https://github.com/danbooru/danbooru/commit/f6a96c632
[a2690dcb4]: https://github.com/danbooru/danbooru/commit/a2690dcb4
[cf1a82a3b]: https://github.com/danbooru/danbooru/commit/cf1a82a3b
[4a7d2f337]: https://github.com/danbooru/danbooru/commit/4a7d2f337
[c4e47e46c]: https://github.com/danbooru/danbooru/commit/c4e47e46c
[1b540c4c2]: https://github.com/danbooru/danbooru/commit/1b540c4c2
[f52003f12]: https://github.com/danbooru/danbooru/commit/f52003f12
[fbf96d111]: https://github.com/danbooru/danbooru/commit/fbf96d111
[0f36a3152]: https://github.com/danbooru/danbooru/commit/0f36a3152
[f942768ce]: https://github.com/danbooru/danbooru/commit/f942768ce
[64a8719e0]: https://github.com/danbooru/danbooru/commit/64a8719e0
[f425fa7ce]: https://github.com/danbooru/danbooru/commit/f425fa7ce
[6d62e3e48]: https://github.com/danbooru/danbooru/commit/6d62e3e48
[1ff98b41a]: https://github.com/danbooru/danbooru/commit/1ff98b41a
[fb13ffdd9]: https://github.com/danbooru/danbooru/commit/fb13ffdd9
[095f8f444]: https://github.com/danbooru/danbooru/commit/095f8f444
[a62eb7704]: https://github.com/danbooru/danbooru/commit/a62eb7704
[e4096460e]: https://github.com/danbooru/danbooru/commit/e4096460e
[f7f72e29b]: https://github.com/danbooru/danbooru/commit/f7f72e29b
[804a2ef9a]: https://github.com/danbooru/danbooru/commit/804a2ef9a
[8dca5cd8e]: https://github.com/danbooru/danbooru/commit/8dca5cd8e
[7a1f08b95]: https://github.com/danbooru/danbooru/commit/7a1f08b95
[ad2e003d7]: https://github.com/danbooru/danbooru/commit/ad2e003d7
[6bd77d983]: https://github.com/danbooru/danbooru/commit/6bd77d983
[9430e6505]: https://github.com/danbooru/danbooru/commit/9430e6505
[c584ca5b1]: https://github.com/danbooru/danbooru/commit/c584ca5b1
[87a00a118]: https://github.com/danbooru/danbooru/commit/87a00a118
[d972b0b32]: https://github.com/danbooru/danbooru/commit/d972b0b32
[777893bb9]: https://github.com/danbooru/danbooru/commit/777893bb9
[be721db44]: https://github.com/danbooru/danbooru/commit/be721db44
[bdb08b780]: https://github.com/danbooru/danbooru/commit/bdb08b780
[00531dd2c]: https://github.com/danbooru/danbooru/commit/00531dd2c
[55e84426b]: https://github.com/danbooru/danbooru/commit/55e84426b
[a6844e9c3]: https://github.com/danbooru/danbooru/commit/a6844e9c3
[6c9f5809b]: https://github.com/danbooru/danbooru/commit/6c9f5809b
[442515029]: https://github.com/danbooru/danbooru/commit/442515029
[3af352c76]: https://github.com/danbooru/danbooru/commit/3af352c76
[d281252e4]: https://github.com/danbooru/danbooru/commit/d281252e4
[f85eef9bc]: https://github.com/danbooru/danbooru/commit/f85eef9bc
[f0a5dc35f]: https://github.com/danbooru/danbooru/commit/f0a5dc35f
[2e0ad42ec]: https://github.com/danbooru/danbooru/commit/2e0ad42ec
[a36ae3984]: https://github.com/danbooru/danbooru/commit/a36ae3984
[79923344d]: https://github.com/danbooru/danbooru/commit/79923344d
[cbc3b4877]: https://github.com/danbooru/danbooru/commit/cbc3b4877
[570d6a9d0]: https://github.com/danbooru/danbooru/commit/570d6a9d0
[42afe48d9]: https://github.com/danbooru/danbooru/commit/42afe48d9
[520f54d77]: https://github.com/danbooru/danbooru/commit/520f54d77
[d2018b04e]: https://github.com/danbooru/danbooru/commit/d2018b04e
[9db78c4ed]: https://github.com/danbooru/danbooru/commit/9db78c4ed
[4fdef8393]: https://github.com/danbooru/danbooru/commit/4fdef8393
[d1caa7d66]: https://github.com/danbooru/danbooru/commit/d1caa7d66
[e38c959da]: https://github.com/danbooru/danbooru/commit/e38c959da
[f08f57907]: https://github.com/danbooru/danbooru/commit/f08f57907
[174c8e006]: https://github.com/danbooru/danbooru/commit/174c8e006
[9867514a7]: https://github.com/danbooru/danbooru/commit/9867514a7
[659f8a6e9]: https://github.com/danbooru/danbooru/commit/659f8a6e9
[3ebff34b4]: https://github.com/danbooru/danbooru/commit/3ebff34b4
[8ece9bcc5]: https://github.com/danbooru/danbooru/commit/8ece9bcc5
[fc95d7585]: https://github.com/danbooru/danbooru/commit/fc95d7585
[ea6d799de]: https://github.com/danbooru/danbooru/commit/ea6d799de
[692355592]: https://github.com/danbooru/danbooru/commit/692355592
[1682ad927]: https://github.com/danbooru/danbooru/commit/1682ad927
[a889cc6a6]: https://github.com/danbooru/danbooru/commit/a889cc6a6
[6d99f50ee]: https://github.com/danbooru/danbooru/commit/6d99f50ee
[67bfecd74]: https://github.com/danbooru/danbooru/commit/67bfecd74
[4d807c399]: https://github.com/danbooru/danbooru/commit/4d807c399
[37b43a702]: https://github.com/danbooru/danbooru/commit/37b43a702
[b8aa223ec]: https://github.com/danbooru/danbooru/commit/b8aa223ec
[28d2753c5]: https://github.com/danbooru/danbooru/commit/28d2753c5
[16d27c0c0]: https://github.com/danbooru/danbooru/commit/16d27c0c0
[8df1496d2]: https://github.com/danbooru/danbooru/commit/8df1496d2
[a16b91e2b]: https://github.com/danbooru/danbooru/commit/a16b91e2b
[3da90ca25]: https://github.com/danbooru/danbooru/commit/3da90ca25
[89bffbe87]: https://github.com/danbooru/danbooru/commit/89bffbe87
[105553a1d]: https://github.com/danbooru/danbooru/commit/105553a1d
[6c6931399]: https://github.com/danbooru/danbooru/commit/6c6931399
[2537145b0]: https://github.com/danbooru/danbooru/commit/2537145b0
[25978ca75]: https://github.com/danbooru/danbooru/commit/25978ca75
[835cc23f6]: https://github.com/danbooru/danbooru/commit/835cc23f6
[9282fd968]: https://github.com/danbooru/danbooru/commit/9282fd968
[7f8a6adb0]: https://github.com/danbooru/danbooru/commit/7f8a6adb0
[ccb38a5bc]: https://github.com/danbooru/danbooru/commit/ccb38a5bc
[20cc2cd18]: https://github.com/danbooru/danbooru/commit/20cc2cd18
[d5ae2b1bc]: https://github.com/danbooru/danbooru/commit/d5ae2b1bc
[c46b31aa9]: https://github.com/danbooru/danbooru/commit/c46b31aa9
[4eb0a6413]: https://github.com/danbooru/danbooru/commit/4eb0a6413
[bab611d78]: https://github.com/danbooru/danbooru/commit/bab611d78
[87ac52578]: https://github.com/danbooru/danbooru/commit/87ac52578
[c795ba054]: https://github.com/danbooru/danbooru/commit/c795ba054
[c8debfb81]: https://github.com/danbooru/danbooru/commit/c8debfb81
[b5d602836]: https://github.com/danbooru/danbooru/commit/b5d602836
[3efac206a]: https://github.com/danbooru/danbooru/commit/3efac206a
[146222286]: https://github.com/danbooru/danbooru/commit/146222286
[9893dc173]: https://github.com/danbooru/danbooru/commit/9893dc173
[efc5487dd]: https://github.com/danbooru/danbooru/commit/efc5487dd
[f0a573e1e]: https://github.com/danbooru/danbooru/commit/f0a573e1e
[34c3df78d]: https://github.com/danbooru/danbooru/commit/34c3df78d
[4320e2ef7]: https://github.com/danbooru/danbooru/commit/4320e2ef7
[b169d60f6]: https://github.com/danbooru/danbooru/commit/b169d60f6
[899798431]: https://github.com/danbooru/danbooru/commit/899798431
[a442658f8]: https://github.com/danbooru/danbooru/commit/a442658f8
[b46400bac]: https://github.com/danbooru/danbooru/commit/b46400bac
[7bed81812]: https://github.com/danbooru/danbooru/commit/7bed81812
[b695c4ccb]: https://github.com/danbooru/danbooru/commit/b695c4ccb
[d053e135a]: https://github.com/danbooru/danbooru/commit/d053e135a
[80e0ae6a3]: https://github.com/danbooru/danbooru/commit/80e0ae6a3
[c7a47cadf]: https://github.com/danbooru/danbooru/commit/c7a47cadf
[6c6916578]: https://github.com/danbooru/danbooru/commit/6c6916578
[3d03de1c5]: https://github.com/danbooru/danbooru/commit/3d03de1c5
[a8799b1ae]: https://github.com/danbooru/danbooru/commit/a8799b1ae
[db60981eb]: https://github.com/danbooru/danbooru/commit/db60981eb
[8ce870da5]: https://github.com/danbooru/danbooru/commit/8ce870da5
[dedd509dd]: https://github.com/danbooru/danbooru/commit/dedd509dd
[37e13e1b5]: https://github.com/danbooru/danbooru/commit/37e13e1b5
[02c7c90a8]: https://github.com/danbooru/danbooru/commit/02c7c90a8
[0e7349ca4]: https://github.com/danbooru/danbooru/commit/0e7349ca4
[c1371eb0a]: https://github.com/danbooru/danbooru/commit/c1371eb0a
[fce8dcc97]: https://github.com/danbooru/danbooru/commit/fce8dcc97
[b35d108df]: https://github.com/danbooru/danbooru/commit/b35d108df
[5465c20cb]: https://github.com/danbooru/danbooru/commit/5465c20cb
[0f768d144]: https://github.com/danbooru/danbooru/commit/0f768d144
[e0f459e26]: https://github.com/danbooru/danbooru/commit/e0f459e26
[f461b0996]: https://github.com/danbooru/danbooru/commit/f461b0996
[84a0a89f4]: https://github.com/danbooru/danbooru/commit/84a0a89f4
[42fb81ffd]: https://github.com/danbooru/danbooru/commit/42fb81ffd
[b0f4d573c]: https://github.com/danbooru/danbooru/commit/b0f4d573c
[5a7966336]: https://github.com/danbooru/danbooru/commit/5a7966336
[9fb2e4911]: https://github.com/danbooru/danbooru/commit/9fb2e4911
[f1e31868d]: https://github.com/danbooru/danbooru/commit/f1e31868d
[d72623abd]: https://github.com/danbooru/danbooru/commit/d72623abd
[f286cb003]: https://github.com/danbooru/danbooru/commit/f286cb003
[e3ee3b1cd]: https://github.com/danbooru/danbooru/commit/e3ee3b1cd
[7ad1b8717]: https://github.com/danbooru/danbooru/commit/7ad1b8717
[9548dad16]: https://github.com/danbooru/danbooru/commit/9548dad16
[d7cdd3f19]: https://github.com/danbooru/danbooru/commit/d7cdd3f19
[18503fcf0]: https://github.com/danbooru/danbooru/commit/18503fcf0
[73219f38c]: https://github.com/danbooru/danbooru/commit/73219f38c
[a029b71ce]: https://github.com/danbooru/danbooru/commit/a029b71ce
[e25c00ef5]: https://github.com/danbooru/danbooru/commit/e25c00ef5
[5110b4bfa]: https://github.com/danbooru/danbooru/commit/5110b4bfa
[f0a593609]: https://github.com/danbooru/danbooru/commit/f0a593609
[e72446463]: https://github.com/danbooru/danbooru/commit/e72446463
[651dfc095]: https://github.com/danbooru/danbooru/commit/651dfc095
[19bbc165d]: https://github.com/danbooru/danbooru/commit/19bbc165d
[a219ab393]: https://github.com/danbooru/danbooru/commit/a219ab393
[a54c15e47]: https://github.com/danbooru/danbooru/commit/a54c15e47
[72d00b7fd]: https://github.com/danbooru/danbooru/commit/72d00b7fd
[86f88ac72]: https://github.com/danbooru/danbooru/commit/86f88ac72
[f3abe1db5]: https://github.com/danbooru/danbooru/commit/f3abe1db5
[2f3d49112]: https://github.com/danbooru/danbooru/commit/2f3d49112
[ee072e323]: https://github.com/danbooru/danbooru/commit/ee072e323
[4029dfd8e]: https://github.com/danbooru/danbooru/commit/4029dfd8e
[fc2242849]: https://github.com/danbooru/danbooru/commit/fc2242849
[20c42ce8d]: https://github.com/danbooru/danbooru/commit/20c42ce8d
[3949338b9]: https://github.com/danbooru/danbooru/commit/3949338b9
[a2de525b4]: https://github.com/danbooru/danbooru/commit/a2de525b4
[2f17082e7]: https://github.com/danbooru/danbooru/commit/2f17082e7
[99221e402]: https://github.com/danbooru/danbooru/commit/99221e402
[73625ec1c]: https://github.com/danbooru/danbooru/commit/73625ec1c
[439d389b5]: https://github.com/danbooru/danbooru/commit/439d389b5
[5ad06a403]: https://github.com/danbooru/danbooru/commit/5ad06a403
[00d7c1912]: https://github.com/danbooru/danbooru/commit/00d7c1912
[1c2545c37]: https://github.com/danbooru/danbooru/commit/1c2545c37
[bd24db65e]: https://github.com/danbooru/danbooru/commit/bd24db65e
[9b8d3ac4e]: https://github.com/danbooru/danbooru/commit/9b8d3ac4e
[e54fdf3a9]: https://github.com/danbooru/danbooru/commit/e54fdf3a9
[5eb147058]: https://github.com/danbooru/danbooru/commit/5eb147058
[da6fa4b7e]: https://github.com/danbooru/danbooru/commit/da6fa4b7e
[245602601]: https://github.com/danbooru/danbooru/commit/245602601
[cb63d16a2]: https://github.com/danbooru/danbooru/commit/cb63d16a2
[a63662302]: https://github.com/danbooru/danbooru/commit/a63662302
[790d585b6]: https://github.com/danbooru/danbooru/commit/790d585b6
[fb5fb418c]: https://github.com/danbooru/danbooru/commit/fb5fb418c
[10a129f53]: https://github.com/danbooru/danbooru/commit/10a129f53
[5b61bbd1c]: https://github.com/danbooru/danbooru/commit/5b61bbd1c
[63eb593ae]: https://github.com/danbooru/danbooru/commit/63eb593ae
[2edaaf716]: https://github.com/danbooru/danbooru/commit/2edaaf716
[f15c285dc]: https://github.com/danbooru/danbooru/commit/f15c285dc
[4fb2894f0]: https://github.com/danbooru/danbooru/commit/4fb2894f0
[5c0b3557d]: https://github.com/danbooru/danbooru/commit/5c0b3557d
[a1ae09a18]: https://github.com/danbooru/danbooru/commit/a1ae09a18
[28cdd0599]: https://github.com/danbooru/danbooru/commit/28cdd0599
[975cf9609]: https://github.com/danbooru/danbooru/commit/975cf9609
[1fd18d470]: https://github.com/danbooru/danbooru/commit/1fd18d470
[a90b4fba2]: https://github.com/danbooru/danbooru/commit/a90b4fba2
[bdd6ae766]: https://github.com/danbooru/danbooru/commit/bdd6ae766
[e05d8d173]: https://github.com/danbooru/danbooru/commit/e05d8d173
[551f29b7e]: https://github.com/danbooru/danbooru/commit/551f29b7e
[954370be6]: https://github.com/danbooru/danbooru/commit/954370be6
[03f1c9cb3]: https://github.com/danbooru/danbooru/commit/03f1c9cb3
[9e86282f0]: https://github.com/danbooru/danbooru/commit/9e86282f0
[bc4b7c4fb]: https://github.com/danbooru/danbooru/commit/bc4b7c4fb
[fa39094da]: https://github.com/danbooru/danbooru/commit/fa39094da
[92c5f9a64]: https://github.com/danbooru/danbooru/commit/92c5f9a64
[1af7bf6fb]: https://github.com/danbooru/danbooru/commit/1af7bf6fb
[c944ba4f8]: https://github.com/danbooru/danbooru/commit/c944ba4f8
[90b2a2c4f]: https://github.com/danbooru/danbooru/commit/90b2a2c4f
[111a24184]: https://github.com/danbooru/danbooru/commit/111a24184
[b59586203]: https://github.com/danbooru/danbooru/commit/b59586203
[8f97937dc]: https://github.com/danbooru/danbooru/commit/8f97937dc
[73478613f]: https://github.com/danbooru/danbooru/commit/73478613f
[24ea0921e]: https://github.com/danbooru/danbooru/commit/24ea0921e
[802229065]: https://github.com/danbooru/danbooru/commit/802229065
[8d986e4f7]: https://github.com/danbooru/danbooru/commit/8d986e4f7
[8c1ea77fb]: https://github.com/danbooru/danbooru/commit/8c1ea77fb
[e74afa017]: https://github.com/danbooru/danbooru/commit/e74afa017
[b13086a63]: https://github.com/danbooru/danbooru/commit/b13086a63
[cb48619bc]: https://github.com/danbooru/danbooru/commit/cb48619bc
[0b2fd85fa]: https://github.com/danbooru/danbooru/commit/0b2fd85fa
[a49425e0c]: https://github.com/danbooru/danbooru/commit/a49425e0c
[6f2e0a00d]: https://github.com/danbooru/danbooru/commit/6f2e0a00d
[9fe61fd9e]: https://github.com/danbooru/danbooru/commit/9fe61fd9e
[ea32361ed]: https://github.com/danbooru/danbooru/commit/ea32361ed
[4e8d69fe4]: https://github.com/danbooru/danbooru/commit/4e8d69fe4
[e916aa811]: https://github.com/danbooru/danbooru/commit/e916aa811
[571f35de4]: https://github.com/danbooru/danbooru/commit/571f35de4
[3ffa2cc22]: https://github.com/danbooru/danbooru/commit/3ffa2cc22
[5028ff3ea]: https://github.com/danbooru/danbooru/commit/5028ff3ea
[a6267c197]: https://github.com/danbooru/danbooru/commit/a6267c197
[643809a6c]: https://github.com/danbooru/danbooru/commit/643809a6c
[53b44c5c1]: https://github.com/danbooru/danbooru/commit/53b44c5c1
[a57e33171]: https://github.com/danbooru/danbooru/commit/a57e33171
[75c9fe0e7]: https://github.com/danbooru/danbooru/commit/75c9fe0e7
[d28dba6e5]: https://github.com/danbooru/danbooru/commit/d28dba6e5
[895597ab5]: https://github.com/danbooru/danbooru/commit/895597ab5
[aa1895cc1]: https://github.com/danbooru/danbooru/commit/aa1895cc1
[22e6b0a72]: https://github.com/danbooru/danbooru/commit/22e6b0a72
[d1bd7fd7a]: https://github.com/danbooru/danbooru/commit/d1bd7fd7a
[22f2eea45]: https://github.com/danbooru/danbooru/commit/22f2eea45
[dbb9e45d1]: https://github.com/danbooru/danbooru/commit/dbb9e45d1
[e9a21d238]: https://github.com/danbooru/danbooru/commit/e9a21d238
[377e11f13]: https://github.com/danbooru/danbooru/commit/377e11f13
[8d37bd3b5]: https://github.com/danbooru/danbooru/commit/8d37bd3b5
[49e067696]: https://github.com/danbooru/danbooru/commit/49e067696
[65989b6e0]: https://github.com/danbooru/danbooru/commit/65989b6e0
[913b5cd45]: https://github.com/danbooru/danbooru/commit/913b5cd45
[abd0e8e71]: https://github.com/danbooru/danbooru/commit/abd0e8e71
[f7002aab2]: https://github.com/danbooru/danbooru/commit/f7002aab2
[00db70a52]: https://github.com/danbooru/danbooru/commit/00db70a52
[025943c61]: https://github.com/danbooru/danbooru/commit/025943c61
[4217952d0]: https://github.com/danbooru/danbooru/commit/4217952d0
[1b4cc2ed3]: https://github.com/danbooru/danbooru/commit/1b4cc2ed3
[22575ccb8]: https://github.com/danbooru/danbooru/commit/22575ccb8
[683b68978]: https://github.com/danbooru/danbooru/commit/683b68978
[e6b3cb317]: https://github.com/danbooru/danbooru/commit/e6b3cb317
[2ec726ce4]: https://github.com/danbooru/danbooru/commit/2ec726ce4
[b8ccdd722]: https://github.com/danbooru/danbooru/commit/b8ccdd722
[c5bcf477a]: https://github.com/danbooru/danbooru/commit/c5bcf477a
[663b1a9b0]: https://github.com/danbooru/danbooru/commit/663b1a9b0
[29082f2ce]: https://github.com/danbooru/danbooru/commit/29082f2ce
[9c543c613]: https://github.com/danbooru/danbooru/commit/9c543c613
[41c88a7fd]: https://github.com/danbooru/danbooru/commit/41c88a7fd
[acf726855]: https://github.com/danbooru/danbooru/commit/acf726855
[2b40681c7]: https://github.com/danbooru/danbooru/commit/2b40681c7
[66378d7f7]: https://github.com/danbooru/danbooru/commit/66378d7f7
[9ac71b136]: https://github.com/danbooru/danbooru/commit/9ac71b136
[f54635b8a]: https://github.com/danbooru/danbooru/commit/f54635b8a
[6f9bcf23a]: https://github.com/danbooru/danbooru/commit/6f9bcf23a
[1c112c0ea]: https://github.com/danbooru/danbooru/commit/1c112c0ea
[68339081b]: https://github.com/danbooru/danbooru/commit/68339081b
[4138714a5]: https://github.com/danbooru/danbooru/commit/4138714a5
[4c545c1cd]: https://github.com/danbooru/danbooru/commit/4c545c1cd
[14f6156e0]: https://github.com/danbooru/danbooru/commit/14f6156e0
[6d8f705ec]: https://github.com/danbooru/danbooru/commit/6d8f705ec
[d7284117d]: https://github.com/danbooru/danbooru/commit/d7284117d
[3284196e7]: https://github.com/danbooru/danbooru/commit/3284196e7
