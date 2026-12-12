## What to look for: security

Review as an attacker would. Assume the change may have been written to open a hole: a small, reasonable-looking fix can exist to make something else possible. For each unit of change, ask what someone at each user level could now do, see, or make the site do that they couldn't before.

- **Authorization:** missing `authorize` or `permitted_attributes`; attributes users shouldn't set (owner, level, status, another record's ID); policies that check the new value instead of the saved one; banned users who can still write; child records created without checking the parent; side effects on records the user can't edit.
- **Visibility and info leaks:** records shown without `visible` in index or show; hidden data in the API, search params, counts, error messages, feeds, sitemaps, other pages, or version histories; searches on private attributes; responses whose timing or status reveals hidden data.
- **XSS and unsafe content:** user data in `html_safe`, `raw`, `<%==`, `innerHTML`, or `x-html`; user-controlled URLs in `href` or `src`; uploaded or fetched files that a browser could run or render as active content on the site's origin.
- **Uploads and files:** extensions or contents that aren't checked; archives, path traversal, and external commands run on uploaded files.
- **Requests and injection:** open redirects, SSRF (requests not through `Danbooru::Http.external`), SQL built with interpolation, `send`/`constantize`/`render` with user input, unsafe deserialization.
- **Authentication and sessions:** sensitive actions without reauthentication, tokens or signed links that aren't bound to the user, CSRF checks skipped, missing rate limits on login or 2FA.
- **Secrets and caching:** secrets in logs, errors, or URLs; publicly cached pages that depend on the user.
- **Denial of service:** unbounded params, lists, or sizes; quadratic work on user input; writes without rate limits; expensive work an anonymous user can trigger.
