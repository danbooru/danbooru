# frozen_string_literal: true

# An API client for Danbooru's internal IQDB instance. Can add images, remove
# images, and search for images in IQDB.
#
# @see https://github.com/danbooru/iqdb
class IqdbClient
  class Error < StandardError; end
  class UnavailableError < Error; end
  attr_reader :iqdb_url, :http

  # Create a new IQDB API client.
  #: (?iqdb_url: String, ?http: Danbooru::Http) -> void
  def initialize(iqdb_url: Danbooru.config.iqdb_url.to_s, http: Danbooru::Http.internal)
    @iqdb_url = iqdb_url.chomp("/")
    @http = http
  end

  def enabled?
    iqdb_url.present?
  end

  concerning :QueryMethods do
    # Search for an image by file, URL, hash, or post ID.
    def search(post_id: nil, media_asset_id: nil, file: nil, hash: nil, url: nil, image_url: nil, file_url: nil, limit: 20)
      limit = limit.to_i.clamp(1, 1000)
      target_url = url.presence || file_url.presence || image_url.presence

      if file.present?
        file = file.tempfile
      elsif target_url.present?
        file = download_file(target_url)
      elsif post_id.present?
        post = Post.find(post_id)
        raise User::PrivilegeError unless post.visible?(CurrentUser.user)
        file = post.file(:"180x180")
      elsif media_asset_id.present?
        media_asset = MediaAsset.find(media_asset_id)
        raise User::PrivilegeError unless media_asset.policy(CurrentUser.user).can_see_image?
        file = media_asset.variant("360x360").open_file
      end

      if hash.present?
        results = query_hash(hash, limit: limit)
      elsif file.present?
        results = query_file(file, limit: limit)
      else
        results = [] #: Array[untyped]
      end

      process_results(results)
    ensure
      file.try(:close)
    end

    def download_file(url)
      url = Danbooru::URL.parse(url)&.to_normalized_s || url
      extractor = Source::Extractor.find(url, fetch_unknown_sites: true) #: Source::Extractor

      parsed_url = extractor.parsed_url

      if parsed_url.nil?
        raise Error, "#{url} is an invalid URL"
      elsif parsed_url.image_url?
        download_url = url
      elsif extractor.image_urls.size > 1
        raise Error, "#{url} has multiple images. Enter the URL of a single image"
      elsif extractor.image_urls.empty?
        raise Error, "#{url} has no images" if extractor.image_urls.empty?
      else
        download_url = extractor.image_urls.first
      end

      download_extractor = Source::Extractor.find(download_url, fetch_unknown_sites: true) #: Source::Extractor
      download_extractor.download_file!(download_url)
    rescue Danbooru::Http::Error => e
      raise Error, e.message
    end

    # Transform the JSON returned by IQDB to add the full post data for each match.
    #
    # @rbs matches: Array[Hash[untyped, untyped]] -- the array of IQDB matches
    # @rbs return: Array[Hash[untyped, untyped]] -- the array of IQDB matches with `post:` keys added
    def process_results(matches)
      posts = Post.includes(:media_asset).where(id: matches.pluck("post_id")).index_by(&:id)

      matches = matches.filter_map do |match|
        post = posts[match["post_id"]]

        # IQDB gives bad matches scores of 50%-70%. Lower the scores with a power curve, so that 70% becomes 50%, and
        # anything above 50% is a potential match.
        score = 100 * ((match["score"] / 100.0)**2)

        next if post.nil?
        { **match, score: score, post: post }.compact.with_indifferent_access
      end

      matches.sort_by { |match| -match["score"] }
    end
  end

  # Add a post to IQDB.
  # @rbs post: Post
  def add_post(post)
    return unless enabled? && post.has_preview?

    post.media_asset.variant(:"180x180").open_file! do |preview_file|
      add(post.id, preview_file)
    end
  end

  concerning :HttpMethods do
    # Search for an image in IQDB by hash.
    # @rbs hash: String
    def query_hash(hash, limit: 20)
      request(:post, "query", params: { hash: hash, limit: limit })
    end

    # Search for an image file in IQDB.
    # @rbs file: File
    def query_file(file, limit: 20)
      media_file = MediaFile.open(file)
      MediaAsset.validate_media_file!(media_file, CurrentUser.user)

      preview = media_file.preview!(180, 180)
      file = HTTP::FormData::File.new(preview)
      request(:post, "query", form: { file: file }, params: { limit: limit })
    rescue MediaAsset::Error => e
      raise Error, e.message
    rescue ExternalCommand::SyscallError => e
      MediaAsset.handle_blocked_file(e, media_file:, user: CurrentUser.user, action: "IQDB search")
      raise Error, "The file couldn't be processed"
    ensure
      preview&.close
      media_file&.close
    end

    # Add a post to IQDB.
    #: (Integer post_id, File file) -> untyped
    def add(post_id, file)
      file = HTTP::FormData::File.new(file)
      request(:post, "images/#{post_id}", form: { file: file })
    end

    # Remove an image from IQDB.
    # @rbs post_id: Integer
    def remove(post_id)
      request(:delete, "images/#{post_id}")
    end

    # Send a request to IQDB.
    # @rbs method: Symbol -- the HTTP method
    # @rbs url: String -- the IQDB url
    # @rbs **options: untyped -- the URL params to send
    def request(method, url, **options)
      return [] if !enabled?
      response = http.timeout(30).send(method, "#{iqdb_url}/#{url}", **options)

      if response.status != 200
        # Errors from IQDB itself are JSON, but connection errors and timeouts have no body.
        raise UnavailableError, "IQDB is unavailable. Try again later." if response.mime_type != "application/json"

        # IQDB returns every exception as a 500. Only these are caused by the request; anything else is IQDB failing.
        error = response.parse
        raise Error, "IQDB error: #{error[:message]}" if error[:exception].in?(%w[iqdb::param_error iqdb::image_error])

        # Only log the message, because it can include internal details like file paths.
        DanbooruLogger.log(UnavailableError.new("IQDB error: #{error[:message]}"))
        raise UnavailableError, "IQDB is unavailable. Try again later."
      end

      response.parse
    end
  end
end
