# frozen_string_literal: true

# A source extractor is used to extract information from a given source URL. It
# extracts all the images and videos from the URL, as well as metadata such as
# the tags, commentary, artist name, profile URL, and additional names and URLs
# for new artist entries.
#
# To add a new site, create a subclass of Source::Extractor and implement the following methods:
#
# * image_urls - The list of images or videos at this URL. Used during uploads.
# * page_url - The page containing the images. Used for post sources.
# * profile_url - The URL of the artist's profile page. Used for artist finding.
# * profile_urls - Extra profile URLs to add to the artist entry.
# * display_name - The artist's display name, if they have one.
# * username - The artist's username, if they have one.
# * other_names - Extra names used in new artist entries.
# * published_at - The time that this URL was first published at the source.
# * updated_at - The time that this URL was last updated at the source.
# * tags - The artist's tags for the work. Used by translated tags.
# * artist_commentary_title - The artist's title of the work. Used for artist commentaries.
# * artist_commentary_desc - The artist's description of the work. Used for artist commentaries.
#
module Source
  class Extractor
    extend Memoist

    # The http timeout to download a file.
    DOWNLOAD_TIMEOUT = 60

    attr_reader :url #: String
    attr_reader :referer_url #: String?
    attr_reader :parsed_url #: Source::URL?
    attr_reader :parsed_referer #: Source::URL?
    attr_reader :parent_extractor #: Source::Extractor?
    attr_reader :default_credentials #: Hash[Symbol | String, String]
    attr_reader :options #: Hash[Symbol, untyped]

    delegate :site_name, to: :parsed_url

    # Should return true if the extractor is configured correctly. Return false
    # if the extractor requires api keys that have not been configured.
    def self.enabled?
      true
    end

    # Return the extractor for the given `url`. The `url` may be either a
    # direct image URL, or the URL of a page containing one or more images.
    #
    # The `referer_url` is optionally provided when uploading direct image URLs
    # with the bookmarklet. This will be the page containing the image. This
    # lets us extract information from sites like Twitter, where the image URL by
    # itself doesn't have enough information to find the page containing the image.
    #
    # @rbs url: String? | Danbooru::URL -- The URL to extract information from.
    # @rbs referer_url: String? -- The page URL if `url` is an image URL.
    # @rbs default_extractor: singleton(Source::Extractor)? -- The extractor to use if no other extractor is found for
    #   this URL.
    # @rbs **options: untyped -- Extra options to pass to the extractor. Use `fetch_unknown_sites: true` to allow
    #   sending requests to sites we don't recognize, e.g. to download an upload.
    # @rbs return: Source::Extractor? -- The extractor, or nil if the URL couldn't be parsed and the default extractor
    #   is nil.
    def self.find(url, referer_url = nil, default_extractor: Extractor::Null, **options)
      parsed_url = Source::URL.parse(url)
      parsed_referer = Source::URL.parse(referer_url)
      parsed_url&.extractor(referer_url: parsed_referer, **options) || default_extractor&.new(url, referer_url: referer_url, **options)
    end

    # Initialize an extractor. Normally one should call `Source::Extractor.find`
    # instead of instantiating an extractor directly.
    #
    # @rbs url: Danbooru::URL | String | nil -- The URL to extract information form.
    # @rbs referer_url: Danbooru::URL | String | nil -- The page URL if `url` is an image URL.
    # @rbs parent_extractor: Source::Extractor? -- The parent of this extractor, if this is a sub extractor.
    # @rbs credentials: Hash[Symbol | String, String] -- The credentials to use for this site (optional). If present,
    #   overrides any credentials from the database or config.
    # @rbs **options: untyped -- Additional extractor-specific options to pass to the extractor.
    # @rbs return: void
    def initialize(url, referer_url: nil, parent_extractor: nil, credentials: {}, **options)
      @url = url.to_s
      @referer_url = referer_url&.to_s
      @parent_extractor = parent_extractor
      @default_credentials = credentials
      @options = options

      @parsed_url = Source::URL.parse(url)
      @parsed_referer = Source::URL.parse(referer_url) if referer_url.present?
      @parsed_referer = nil if !allow_referer?
    end

    # Normally if the main URL and the referer URL are from two different sites, then we ignore the referer URL. For
    # example, a Twitter image URL with a Pixiv referer URL will ignore the Pixiv referer, because the Twitter image
    # doesn't belong to a Pixiv post. This allows this behavior to be overidden for extractors that allow referers from
    # other sites (see Source::Extractor::Google).
    def allow_referer?
      parsed_url&.image_url? && parsed_referer&.extractor_class == self.class
    end

    # The list of input URLs. Includes both the primary URL and the secondary referer URL, if it exists.
    def parsed_urls
      [parsed_url, parsed_referer].compact
    end

    # The list of image (or video) URLs extracted from the target URL.
    #
    # If the target URL is a page, this should be every image on the page. If
    # the target URL is a single image, this should be the image itself.
    def image_urls #: Array[String]
      []
    end

    # The URL of the page containing the image, or nil if it can't be found.
    #
    # The source of the post will be set to the page URL if it's not possible
    # to convert the image URL to a page URL for this site.
    #
    # For example, for sites like Twitter and Tumblr, it's not possible to
    # convert image URLs to page URLs, so the page URL will be used as the
    # source for these sites. For sites like Pixiv and DeviantArt, it is
    # possible to convert image URLs to page URLs, so the image URL will be
    # used as the source for these sites. This is determined by whether
    # `Source::URL#page_url` returns a URL or nil.
    def page_url #: String?
      parsed_url&.page_url || parsed_referer&.page_url
    end

    # A name to suggest as the artist's tag name when creating a new artist. It should follow the rules for tag names
    # (see TagNameValidator) and hopefully be unique.
    #
    # By default, it's based on the artist's username, if they have one and it can be converted to a valid tag name,
    # otherwise on their display name.
    #
    # This is only used for suggesting tag names for new artists, and nothing else.
    def tag_name #: String?
      self.class.normalize_tag_name(username) || self.class.normalize_tag_name(display_name)
    end

    # The artists's primary name on the site. If the site has both display names and usernames, this should be their
    # display name. If the site only has usernames, this should be their username.
    def artist_name #: String?
      display_name.presence || username
    end

    # The artists's display name, if the site has display names.
    #
    # On most sites, the display name has fewer character restrictions than usernames, can be changed at will, and is
    # not unique to the user. Often it can contain CJK characters or emojis, so it can be difficult to convert to a tag
    # name.
    #
    # This will be listed as an other name in the artist's artist entry, and will be the second choice to suggest as
    # their tag name, after their username.
    def display_name #: String?
      nil
    end

    # The artist's username, if the site has usernames. This might also be called their login name, screen name, account
    # name, or handle.
    #
    # On most sites, the username is restricted to letters, numbers, and a few punctuation characters (usually "-", "_",
    # and "."). Usernames are usually unique for the site, but usually they can be changed by the user, so two different
    # users could have the same username at different points in time.
    #
    # This will be listed as an other name in the artist's artist entry, and will be the first choice to suggest as
    # their tag name.
    def username #: String?
      nil
    end

    # A list of all names associated with the artist. These names will be suggested
    # as other names when creating a new artist.
    def other_names #: Array[String]
      [artist_name, display_name, username].filter_map(&:presence).uniq(&:downcase)
    end

    # Convert a string to a tag name, or return nil if it can't be converted to a valid tag name.
    #
    # @rbs name: String? -- An artist name to convert to a tag name.
    # @rbs return: String? -- The tag name, or nil if it can't be converted to a valid tag name.
    def self.normalize_tag_name(name)
      name.to_s.downcase.gsub(/[^a-z0-9._-]/, "_").squeeze("_").gsub(/\A[^a-z0-9]+|[^a-z0-9]+\z/, "").presence
    end

    # A link to the artist's profile page on the site. This will be used for
    # artist finding purposes, so it needs to match the URL in the artist entry.
    def profile_url #: String?
      nil
    end

    # A list of all profile urls associated with the artist. These urls will
    # be suggested when creating a new artist.
    def profile_urls #: Array[String]
      [profile_url].compact
    end

    # The artist's title of the work. Used for the artist commentary.
    def artist_commentary_title #: String?
      nil
    end

    # The artist's description of the work. Used for the artist commentary.
    def artist_commentary_desc #: String?
      nil
    end

    # Download the file at the given url. Raises Danbooru::Http::DownloadError if the download fails, or
    # Danbooru::Http::FileTooLargeError if the file is too large.
    #
    # @rbs download_url: String
    # @rbs return: untyped -- The downloaded MediaFile.
    def download_file!(download_url)
      _response, file = http_downloader.download_media(download_url)
      file
    end

    # @rbs return: untyped -- The HTTP client to use for API or HTML requests. Extractors can override this to add
    #   custom headers or cookies.
    memoize def http
      Danbooru::Http.external.follow(allow: ->(from_url, to_url) { to_url.host == from_url.host || can_fetch?(to_url.to_s) })
    end

    # Whether we can send requests to sites we don't recognize. Checks the original extractor's options, because this may
    # be a sub extractor, e.g. for a link inside a post.
    def fetch_unknown_sites? #: bool
      (parent_extractors.last || self).options.fetch(:fetch_unknown_sites, false)
    end

    # Whether we can send a request to a URL that another site redirected us to. Only sites with an extractor and a
    # listed domain count as known, because some URL classes match names or paths on any domain.
    #
    # @rbs url: String? -- The URL to check.
    # @rbs return: bool -- True if the URL's site is known, or if we can fetch unknown sites.
    def can_fetch?(url)
      return true if fetch_unknown_sites?

      parsed_url = Source::URL.parse(url)
      return false if parsed_url.nil? || Source::Site.find_by_domain(parsed_url.domain).empty?

      parsed_url.extractor_class.present? && parsed_url.extractor_class != Source::Extractor::Null
    end

    # @rbs return: untyped -- The HTTP client to use for downloading files. Extractors can override this to add custom
    #   headers or cookies.
    memoize def http_downloader
      http.timeout(DOWNLOAD_TIMEOUT).max_size(MediaAsset::MAX_FILE_SIZE).use(:spoof_referrer).use(:unpolish_cloudflare)
    end

    # @return [Integer, nil] The max number of files that uploads can download from this site at the same time, or nil
    #   for no limit. Extractors can override this for sites that return errors when too many files are downloaded at
    #   once. See ProcessUploadMediaAssetJob.
    def max_concurrent_downloads
      nil
    end

    # Fetch the given URL and return the parsed response, or nil on a non-2xx response. Also tracks whether the
    # credentials succeeded or failed if the site uses credentials.
    #
    # @rbs url: String? -- The URL to fetch.
    # @rbs cache: ActiveSupport::Duration -- The duration to cache the response for. Defaults to 1 minute.
    # @rbs params: Hash[untyped, untyped] -- The query params for the URL.
    # @rbs headers: Hash[untyped, untyped] -- Extra headers to send with this request only.
    # @rbs format: Symbol? -- The format to parse the response as. Defaults to the response's content type. Must be
    #   :xml for XML responses. Only use :xml for trusted sites.
    # @rbs return: untyped -- The parsed response. For HTML requests this will be a Nokogiri document; for JSON or
    #   XML requests it will be a hash or array. If the request fails or the response can't be parsed, returns nil.
    def parsed_get(url, cache: 1.minute, params: {}, headers: {}, format: nil)
      return nil if url.blank?

      response = http.cache(cache).headers(headers).get(url, params: params)
      update_credentials!(response)

      response.parse(format) if response.status.success?
    rescue Danbooru::Http::ParseError
      nil
    end

    # Called after each HTTP request to track whether the credentials succeeded or failed. Extractors can override this
    # to customize how errors are handled.
    #
    # @rbs response: Danbooru::Http::Response -- The response from the HTTP request.
    # @rbs **metadata: untyped -- Extra metadata to record on the credential.
    # @rbs return: void
    def update_credentials!(response, **metadata)
      return if site_credential.nil?

      case response.status
      when 401
        site_credential.error!(:invalid, **metadata)
      when 429
        site_credential.error!(:rate_limited, **metadata)
      else
        site_credential.success!(**metadata)
      end
    end

    # @rbs return: Array[untyped] -- All credentials available for this site. May be empty if none are configured or
    #   working. May be overriden by extractors to filter out rate-limited credentials. Credentials are taken from the constructor,
    #   the environment, the config file, or the database, in that order.
    memoize def site_credentials
      if default_credentials.present?
        SiteCredential.for_site(site_name, default_credentials: default_credentials)
      else
        SiteCredential.for_site(site_name)
      end
    end

    # @rbs return: untyped -- Which credential to use for this site. May be nil if none are configured or working.
    #   Extractors can override this to pick the best credential if multiple are available. The default is to choose the
    #   least recently used credential.
    memoize def site_credential
      site_credentials.min_by { |c| c.last_used_at.to_i }
    end

    # @rbs return: Hash[String | Symbol, String] -- A hash containing the credentials to use for this site. The format
    #   of this hash is different for each site; see models/site_credential.rb to see what it contains.
    memoize def credentials
      site_credential&.credential&.with_indifferent_access || {}
    end

    # Find the artist(s) associated with this source URL. For known sites (e.g., art platforms shared by many artists),
    # we extract the profile URL(s) and look for artist entries with a matching profile URL. For URLs from unknown sites
    # (e.g., personal artist websites), we look for a prefix match of the URL (that is, we look for artist URLs that are
    # from the same site and that have the same subfolders).
    def artists #: untyped
      if parsed_url&.profile_url?
        Artist.active.has_normalized_url([parsed_url&.profile_url])
      elsif parsed_url&.recognized?
        Artist.active.has_normalized_url(profile_urls)
      else
        ArtistFinder.find_artists(url)
      end
    end

    # A new artist entry with suggested defaults for when the artist doesn't
    # exist. Used in Artist.new_with_defaults to prefill the new artist form.
    def new_artist
      Artist.new(
        name: tag_name,
        other_names: other_names,
        url_string: profile_urls.join("\n"),
      )
    end

    def published_at #: (Time | ActiveSupport::TimeWithZone)?
      nil
    end

    def updated_at #: (Time | ActiveSupport::TimeWithZone)?
      nil
    end

    # The artist's tags for the work, as [tag name, tag URL] pairs. The URL may be nil.
    def tags #: Array[[String, String?]]
      (@tags || []).uniq
    end

    def normalized_tags #: Array[String]
      tags.flat_map { |tag, _url| TagNormalizer.normalize(tag) }.sort.uniq
    end

    def translated_tags
      translated_tags = translate_tags(normalized_tags).values.flatten.uniq
      translated_tags = translated_tags.reject(&:artist?).reject(&:is_deprecated?)

      translated_tags.sort_by do |tag|
        [TagCategory.categorized_list.index(tag.category_name.downcase), tag.name]
      end
    end

    # Given a list of tags from the source site, return a hash mapping each tag to an array of corresponding Danbooru tags.
    def translate_tags(untranslated_tags)
      Tag.translate(untranslated_tags)
    end

    def dtext_artist_commentary_title #: String?
      self.class.to_dtext(artist_commentary_title)
    end

    def dtext_artist_commentary_desc #: String?
      self.class.to_dtext(artist_commentary_desc)
    end

    # A hash containing the results of any API calls made by the extractor. For debugging purposes only.
    def api_response
      nil
    end

    def to_h
      {
        page_url: page_url,
        image_urls: image_urls,
        artist: {
          display_name: display_name,
          username: username,
          profile_urls: profile_urls,
          artists: artists.as_json(only: %i[id name]),
        },
        published_at: published_at,
        updated_at: updated_at,
        tags: tags,
        artist_commentary: {
          title: artist_commentary_title,
          description: artist_commentary_desc,
          dtext_title: dtext_artist_commentary_title,
          dtext_description: dtext_artist_commentary_desc,
        },
      }
    end

    def to_json(*_args)
      to_h.to_json
    end

    # Check whether a URL exists with a HEAD request. Used to guess full image URLs, so the timeout is short.
    #
    # @rbs url: String? -- The URL to check.
    # @rbs timeout: ActiveSupport::Duration -- How long to wait for the response.
    # @rbs return: bool -- True if the URL returned a 2xx response, false if it didn't or the request failed.
    def http_exists?(url, timeout: 5.seconds)
      return false if url.blank?
      http_downloader.timeout(timeout.to_f).head(url).status.success?
    end

    # Return the list of image URL extractors.
    def image_sources #: Array[Source::Extractor?]
      image_urls.map { |image_url| Source::Extractor.find(image_url, parent_extractor: self) }
    end

    # Iterate across the chain of parent extractors, or return an enumerator that does if no block is given.
    #
    #: () { (Source::Extractor) -> void } -> void
    #: () -> Enumerator[Source::Extractor, void]
    def each_parent
      return enum_for(:each_parent) unless block_given?

      parent = parent_extractor
      while parent.present?
        yield parent
        parent = parent.parent_extractor
      end
    end

    # Return the list of parent extractors.
    def parent_extractors #: Array[Source::Extractor]
      each_parent.to_a
    end

    memoize def test_case
      file_sizes = image_urls.map do |url| # rubocop:disable Lint/UselessAssignment
        # Ask for the uncompressed file, so the Content-Length isn't the gzipped size. Download the file if the server
        # doesn't send a Content-Length.
        response = http_downloader.headers("Accept-Encoding": "identity").head(url)
        file_size = response.headers["Content-Length"]&.to_i if response.status.success?
        if file_size.nil?
          file = download_file!(url)
          file_size = file.file_size
        end

        "{ file_size: #{file_size.to_fs(:delimited, delimiter: "_")} }" # 1234567 -> "1_234_567"
      rescue Danbooru::Http::Error
        "{ file_size: 0 }"
      ensure
        file&.close
      end

      template = Erubi::Engine.new <<~TEST.chomp
        strategy_should_work(
          <%= url.inspect %>,
        <% if image_urls.empty? -%>
          image_urls: [],
        <% elsif image_urls.one? %>
          image_urls: %w[<%= image_urls.first %>],
          media_files: [<%= file_sizes.first %>],
        <% else %>
          image_urls: %w[
            <%= image_urls.join("\n    ") %>
          ],
          media_files: [
            <%= file_sizes.join(",\n    ") %>,
          ],
        <% end %>
          page_url: <%= page_url.inspect %>,
          profile_url: <%= profile_url.inspect %>,
        <% if profile_urls.empty? %>
          profile_urls: [],
        <% else %>
          profile_urls: %w[<%= profile_urls.join(" ") %>],
        <% end %>
          display_name: <%= display_name.inspect %>,
          username: <%= username.inspect %>,
        <% if published_at.nil? %>
          published_at: nil,
        <% else %>
          published_at: Time.parse(<%= published_at.iso8601(fraction_digits=6).inspect %>),
        <% end %>
        <% if updated_at.nil? %>
          updated_at: nil,
        <% else %>
          updated_at: Time.parse(<%= updated_at.iso8601(fraction_digits=6).inspect %>),
        <% end %>
        <% if tags.empty? %>
          tags: [],
        <% else %>
          tags: [
            <%= tags.map(&:inspect).join(",\n    ") %>,
          ],
        <% end %>
          dtext_artist_commentary_title: <%= dtext_artist_commentary_title.inspect %>,
        <% if dtext_artist_commentary_desc.nil? -%>
          dtext_artist_commentary_desc: nil,
        <% elsif dtext_artist_commentary_desc.lines.size <= 1 %>
          dtext_artist_commentary_desc: <%= dtext_artist_commentary_desc.inspect %>,
        <% else %>
          dtext_artist_commentary_desc: <<~EOS.chomp,
        <%= dtext_artist_commentary_desc.to_s.gsub(/^/, "    ") %>
          EOS
        <% end %>
        )
      TEST

      eval(template.src)
    end

    # Convert commentary to dtext by stripping html tags. Sites can override
    # this to customize how their markup is translated to dtext.
    def self.to_dtext(text)
      text = text.to_s
      text = Rails::Html::FullSanitizer.new.sanitize(text, encode_special_chars: false)
      text = CGI.unescapeHTML(text)
      text.strip
    end

    def inspect
      variables = instance_values.reject { |key, _| key.starts_with?("_memoized") || key == "sub_extractor" }.compact_blank
      state = variables.map { |name, value| "@#{name}=#{value.inspect}" }.join(" ")
      "#<#{self.class.name} #{state}>"
    end
  end
end
