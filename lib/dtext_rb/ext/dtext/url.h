#ifndef DTEXT_URL_H
#define DTEXT_URL_H

#include <string>
#include <algorithm>
#include <vector>

inline unsigned char ascii_tolower(unsigned char c) {
  return (c >= 'A' && c <= 'Z') ? c ^ 0x20 : c;
}

inline bool ascii_iequals(const std::string_view a, const std::string_view b) {
  return std::ranges::equal(a, b, [](unsigned char x, unsigned char y) { return ascii_tolower(x) == ascii_tolower(y); });
}

namespace DText {

class URL {
 public:
  const std::string_view url;
  std::string_view scheme;
  std::string_view origin; // `https://example.com:3000`, or empty if the URL doesn't have a scheme, like `/booru`.
  std::string_view domain;
  std::string_view path;
  std::string_view query;
  std::string_view fragment;

  URL(std::string_view url) : url(url) {
    parse();
  }

  // True if the URL is on this domain, ignoring case. False if the URL doesn't have a domain, like `/posts`.
  bool has_domain(const std::string_view name) const {
    return !domain.empty() && ascii_iequals(domain, name);
  }

  // True for `/posts` or `#dtext-see-also`, but not for protocol-relative URLs like `//example.com`.
  bool is_relative() const {
    return url.starts_with('#') || (url.starts_with('/') && !is_protocol_relative());
  }

  // True for `//example.com`, or `/\example.com`, which browsers treat the same.
  bool is_protocol_relative() const {
    return url.starts_with("//") || url.starts_with("/\\");
  }

  // Resolve a link relative to this URL, like browsers do. If this URL is `https://example.com/booru`, then:
  //
  // * `/posts/1` => `https://example.com/posts/1`
  // * `//example.org` => `https://example.org`
  // * `#dtext-see-also` => `#dtext-see-also` (so that it stays on the current page)
  //
  // If this URL is only a path, like `/booru`, then links are returned as is.
  std::string resolve(const URL& link) const {
    if (link.is_protocol_relative()) {
      return (scheme.empty() ? "" : std::string(scheme) + ":") + std::string(link.url);
    } else if (link.url.starts_with('/')) {
      return std::string(origin) + std::string(link.url);
    } else {
      return std::string(link.url);
    }
  }

  const std::vector<std::string_view> path_components() const {
    std::vector<std::string_view> output;

    for (size_t previous = 0, current = 0; current != std::string_view::npos; previous = current + 1) {
      current = path.find_first_of('/', previous);

      if (current > previous && previous < path.size()) {
        output.push_back(path.substr(previous, current - previous));
      }
    }

    return output;
  }

 private:

  // Parse a URL like `https://danbooru.donmai.us:443/posts/1234?q=touhou#comment-1234`, or without the `https:`, or only
  // a path like `/booru`. This is done by hand instead of with std::regex because std::regex recurses once per character
  // and overflows the stack on long URLs.
  void parse() {
    if (url.starts_with('/') && !is_protocol_relative()) {
      parse_path(url);
      return;
    }

    auto rest = url;
    std::string_view parsed_scheme;

    // `https:`
    if (!is_protocol_relative()) {
      auto scheme_end = rest.find(':');
      if (scheme_end == 0 || scheme_end == std::string_view::npos || !std::all_of(rest.begin(), rest.begin() + scheme_end, [](unsigned char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); })) {
        return;
      }
      parsed_scheme = rest.substr(0, scheme_end);
      rest.remove_prefix(scheme_end + 1);

      // `mailto:` URLs don't have a domain, even when they're written like `mailto://example.com`.
      if (!rest.starts_with("//") || ascii_iequals(parsed_scheme, "mailto")) {
        scheme = parsed_scheme;
        return;
      }
    }

    // `//`
    rest.remove_prefix(2);

    // `danbooru.donmai.us`, or an IPv6 address like `[::1]`
    auto domain_end = std::min(rest.find_first_of("/\\?#:", rest.starts_with('[') ? rest.find(']') : 0), rest.size());
    if (domain_end == 0) {
      return;
    }
    auto parsed_domain = rest.substr(0, domain_end);
    rest.remove_prefix(domain_end);

    // `:443`
    if (rest.starts_with(':')) {
      auto port_end = std::min(rest.find_first_not_of("0123456789", 1), rest.size());
      rest.remove_prefix(port_end);
    }
    auto parsed_origin = parsed_scheme.empty() ? "" : url.substr(0, url.size() - rest.size());

    if (!parse_path(rest)) {
      return;
    }

    scheme = parsed_scheme;
    origin = parsed_origin;
    domain = parsed_domain;
  }

  // Parse the part of the URL after the domain, like `/posts/1234?q=touhou#comment-1234`. Returns false if it's invalid.
  bool parse_path(std::string_view rest) {
    // `/posts/1234` (browsers treat `\` like `/`)
    std::string_view parsed_path;
    if (rest.starts_with('/') || rest.starts_with('\\')) {
      auto path_end = std::min(rest.find_first_of("?#"), rest.size());
      parsed_path = rest.substr(1, path_end - 1);
      rest.remove_prefix(path_end);
    }

    // `?q=touhou`
    std::string_view parsed_query;
    if (rest.starts_with('?')) {
      auto query_end = std::min(rest.find('#'), rest.size());
      parsed_query = rest.substr(1, query_end - 1);
      rest.remove_prefix(query_end);
    }

    // `#comment-1234` (can't contain line breaks, like `.` in a regex)
    std::string_view parsed_fragment;
    if (rest.starts_with('#')) {
      parsed_fragment = rest.substr(1);
      if (parsed_fragment.find_first_of("\r\n") != std::string_view::npos) {
        return false;
      }
      rest = {};
    }

    // Anything left over (e.g. `:443x`) means the URL is invalid.
    if (!rest.empty()) {
      return false;
    }

    path = parsed_path;
    query = parsed_query;
    fragment = parsed_fragment;
    return true;
  }
};

}

#endif
