# Source

URL parsers and extractors for the sites that posts come from, like Pixiv and Twitter.

See [test/unit/source/README.md](../../../test/unit/source/README.md) for how to write the tests.

## How it works

Each site has a URL class, and usually an extractor:

- **`Source::URL`** ([url.rb](url.rb), [url/](url)) parses a URL and picks which extractor to use. It determines which site it belongs to, whether it's an image, page, or profile URL, and parses any useful information from it. It also converts URLs to other types (sample → full size, page → profile).
- **`Source::Extractor`** ([extractor.rb](extractor.rb), [extractor/](extractor)) fetches the images, artist, tags, and commentary for a URL.
- **`Source::Site`** ([site.rb](site.rb)) describes a site: its name, homepage, domains, and credentials.

A URL is handled like this:

1. `Source::URL.parse(url)` looks up the URL's domain to find which URL classes handle that domain, then uses `match?` to find which class handles the URL. If none do, it tries every URL class, then falls back to `Source::URL::Null`.
2. `Source::Extractor.find(url, referer_url)` looks up the URL to find which extractor to use. That's usually the extractor with the same name (`Source::URL::Pixiv` → `Source::Extractor::Pixiv`). Sites with several kinds of pages, like Reddit and Ko-fi, use the `extractor_class` method to decide which extractor to use. URLs with no extractor get `Source::Extractor::Null`, the generic extractor, which also detects sites on custom domains like Tumblr and Blogger. It has to fetch the page to do that, so it only does it when you pass `fetch_unknown_sites: true` to `find`. Only pass it when we have to download a file from any site, like for uploads, because it lets users make us send requests to any site they want.

The `referer_url` is the page an image URL came from, for sites like Twitter where the image URL alone doesn't say which post it belongs to. By default, extractors drop it unless the URL is an image URL and the referer uses the same extractor (`allow_referer?`).

## Add a site

1. Add a URL class in [url/](url) that declares the site with `site`, and implements `self.match?`, `parse`, `image_url?`, `page_url`, `profile_url`, and `image_sample?` if the site has samples. List its domains with `domains` in the `site` block, including CDNs shared with other sites.
2. If the site needs a login or API key, declare it with `credential` in the `site` block, with a default from a new option in [config/danbooru_default_config.rb](../../../config/danbooru_default_config.rb).
3. Add an extractor in [extractor/](extractor) with the same name, implementing the methods listed at the top of [extractor.rb](extractor.rb). Read credentials with `credentials[:name]`. If the extractor can't work without them, override `self.enabled?` to return `SiteCredential.for_site("<Site>").present?`.
4. Add the site's logo as `public/logos/<site-name>-logo.png` (see [public/logos/README.md](../../../public/logos/README.md)).
5. Declare the extractor's `parsed_url` type in [sig/source/extractors.rbs](../../../sig/source/extractors.rbs), and check it with `bundle exec steep check` (see [sig/README.md](../../../sig/README.md)).
6. Add URL and extractor tests under [test/unit/source](../../../test/unit/source).

## Test and debug

```bash
bin/test-sources pixiv   # run the URL and extractor tests for one site
bin/test-sources ls      # list the sites that have tests
```

To see what an extractor returns, open `http://localhost:3000/source?url=<url>`. In development, add `&mode=test` to generate a test case for it. This doesn't work for sites on custom domains, which `/source` doesn't fetch. Use the command in [the test README](../../../test/unit/source/README.md) for those.

## Where the results are used

| Method | Used for |
|--------|----------|
| `Extractor#image_urls` | The files to download when uploading, and for IQDB searches and post replacements. |
| `Source::URL#page_url` | Whether an image URL can stay as the post's source (`UploadMediaAsset#canonical_url`), and the link shown for it (`Post#normalized_source`). |
| `Extractor#page_url` | The post's source when the image URL can't be converted to a page URL. |
| `Source::URL#profile_url` | Normalizing artist URLs (`ArtistURL`), and finding the artist from a profile URL. |
| `Extractor#profile_url`, `#profile_urls` | Finding the artist (`Extractor#artists`) and adding their tag on upload, and the URLs for new artist entries. |
| `Extractor#display_name`, `#username` | The artist shown on the upload page, and the suggested names for new artist entries (`Extractor#new_artist`). |
| `Extractor#tags` | Translated tags on the upload page. |
| `Extractor#artist_commentary_title`, `#artist_commentary_desc` | The artist commentary on the upload page, through their `dtext_` versions. |
| `Source::URL#bad_source?`, `#bad_link?` | The `bad_source` and `bad_link` tags on posts. |
| `Source::URL#bad_link?`, `#image_sample?` | Warnings on the upload page. |

## Rules

### General

- Don't raise exceptions. Return nil or empty values when data is missing, a request fails, or the URL doesn't match. Remember the `else` in `case` statements.
- Use our own helpers, like `Danbooru::URL.escape` instead of `CGI.escape`, and `String#parse_json` instead of `JSON.parse`.
- Keep URL parsers and extractors independent of Danbooru. Put Danbooru-specific logic, like the sort order of artist URLs, in the Danbooru code that uses them (`ArtistURL`), not in `Source::URL`.

### URL parsers

- Don't do HTTP requests or database queries in `Source::URL` classes. Do them in the extractor.
- Parse every URL format the site uses, not only the one you were given. This includes full-size images, samples, thumbnails, videos, page URLs, profile URLs, short links, and other subdomains and CDNs. Find real URLs in `/artist_urls` and `source:` searches, and missed formats in gallery-dl and Image Max URL.
- Keep support for old URL formats when a site changes. We still have to parse them in existing post sources and artist URLs.
- Put working example URLs in the comments above every URL regex or URL template.
- Don't accept bogus URLs, such as URLs containing malformed IDs or missing IDs.
  - Match IDs exactly, with the characters the site uses, like `/\A\d+\z/`. Don't assume a length unless the format is fixed, like an MD5 hash. Sites outgrow their old ID lengths.
  - Be lenient with parts of the URL you ignore, like titles, slugs, and extra params.
  - Don't parse the site's own pages, like `/posts` or `/login`, as usernames. Match these reserved names case-insensitively.
  - Check usernames in subdomains like any other ID, with something like `/\A[a-zA-Z0-9-]+\z/`, and skip the site's own subdomains, like `www`, `api`, `static`, or CDNs.
  - Reject `.` and `..` as IDs or path segments. They change the path when put into a URL.
  - Put specific patterns before generic ones in `case` statements, and match the subdomain too, so a catch-all like `in username, *rest` doesn't match other subdomains or page types.
  - Use `\A` and `\z` in regexes to match the start and end of the string, instead of `^` and `$` to match the beginning or ending of the line.
- Build generated URLs from a fixed `https://` site and the parsed IDs. Don't copy the input's scheme, port, userinfo, mirror domain, query, or raw path, and don't use `url.to_s` as a page URL. Don't build URLs with `Addressable::URI.join` or by concatenating input, since a path like `//example.com` changes the host.
- Only accept URLs nested in params, like `?url=` or `?imageUrl=`, when they belong to the same site. Parse them with `Source::URL.parse` and check the site, and unwrap at most one level instead of re-parsing recursively.
- Override `bad_source?` and `bad_link?` only when the defaults are wrong for the site, and return nil when you aren't sure.

### Extractors

- Use a separate extractor for each type of page, like posts, comments, or community posts, chosen by `extractor_class` in the URL class, instead of one extractor that checks the URL type in every method. See [extractor/reddit_comment.rb](extractor/reddit_comment.rb) and [extractor/kofi_post.rb](extractor/kofi_post.rb).
- `image_urls` should return the highest quality, highest resolution images available.
  - For an image URL, return the best available version of that image, rewriting samples and thumbnails to full size when possible.
  - For a page URL, return every image on the page.
- Only return data for the given URL itself. Don't extract data recursively from quoted, reblogged, or parent posts.
  - `published_at` should return when the extracted resource itself was published, not the post it belongs to. For page URLs, that's the post's date. For image and video URLs, return the file's own date if the site gives one, and nil otherwise, not the post's date.
- Handle deleted, private, age-restricted, followers-only, and redirected posts.
- Make requests with the extractor's `http` and `parsed_get`, not your own HTTP client.
- Pass `parent_extractor: self` when looking up another URL, so it uses the same options, like `fetch_unknown_sites`.
- Memoize API responses, and avoid unnecessary requests and redirects.
- Use site credentials instead of hardcoding API keys, cookies, or tokens.
- Return the commentary in the site's native format from `artist_commentary_desc`, and override `dtext_artist_commentary_desc` to convert it with `DText.from_html(html, base_url: "https://<site>")`. If the native format isn't HTML, convert it to HTML first in `html_artist_commentary_desc` (see [extractor/twitter.rb](extractor/twitter.rb)). Don't directly convert commentaries to DText or write your own DText conversion; convert to HTML and use `DText.from_html` instead.
- Normalize whitespace when converting commentaries, and expand shortened URLs to full URLs.
- When handling dates or times, don't assume timezones are UTC. Some sites use local timezones without identifying which timezone it is.
- Put example JSON or HTML fragments in the comments above any tricky parsing code. Keep fragments short, ideally one line.

### Tests

- Only use real URLs in tests. Don't create fake URLs, don't stub or fake HTTP responses, and don't mock responses to test a hypothetical bug that you can't trigger with a real URL. URL parser tests can use fake malformed URLs to test typos and crafted URLs.
- Test URL parsers with hostile input, like `%FF`, `\` and `%5C`, `..`, empty and non-numeric IDs, uppercase hosts, and reserved names in place of usernames.
- Generate full extractor test cases (see [Test and debug](#test-and-debug)), and cover the cases listed in the [source tests README](../../../test/unit/source/README.md#coverage).
- Skip tests that need credentials when they aren't set, with `skip "..." unless Source::Extractor::<Site>.enabled?`.
