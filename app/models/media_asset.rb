# frozen_string_literal: true

class MediaAsset < ApplicationRecord
  class Error < StandardError; end

  FILE_TYPES = %w[jpg png gif webp avif mp4 webm swf zip]
  FILE_MIME_TYPES = %w[image/jpeg image/png image/gif image/webp image/avif video/mp4 video/webm application/x-shockwave-flash video/x-ugoira]
  FILE_KEY_LENGTH = 12
  VARIANTS = %i[180x180 360x360 720x720 sample full original]
  MAX_FILE_SIZE = Danbooru.config.max_file_size.to_i
  MAX_VIDEO_DURATION = Danbooru.config.max_video_duration.to_i
  MAX_IMAGE_RESOLUTION = Danbooru.config.max_image_resolution
  MAX_IMAGE_WIDTH = Danbooru.config.max_image_width
  MAX_IMAGE_HEIGHT = Danbooru.config.max_image_height
  MIN_IMAGE_SIZE = 10

  # The max size of images that have to be decoded all at once, like GIFs, WebPs, and progressive JPEGs (see
  # `MediaFile::Image#in_memory_size`). Bigger images could exceed the memory limit of bin/image, and be reported as
  # corrupt instead of too large.
  MAX_IN_MEMORY_SIZE = 1.gigabyte

  # The max resolution of WebPs. It's lower because libvips keeps about five copies of a WebP in
  # memory while decoding it.
  MAX_WEBP_RESOLUTION = 12_800 * 12_800

  LARGE_IMAGE_WIDTH = Danbooru.config.large_image_width

  attribute :id
  attribute :created_at
  attribute :updated_at
  attribute :md5
  attribute :file_ext
  attribute :file_size
  attribute :image_width
  attribute :image_height
  attribute :duration
  attribute :status
  attribute :is_public, default: true
  attribute :pixel_hash, :md5

  has_one :post, foreign_key: :md5, primary_key: :md5, inverse_of: :media_asset
  has_many :old_post_replacements, class_name: "PostReplacement", foreign_key: :old_media_asset_id, inverse_of: :old_media_asset
  has_many :replaced_posts, through: :old_post_replacements, source: :post
  has_one :media_metadata, dependent: :destroy
  has_many :upload_media_assets, dependent: :destroy
  has_many :uploads, through: :upload_media_assets
  has_many :uploaders, through: :uploads, class_name: "User", foreign_key: :uploader_id
  has_many :ai_tags
  has_many :dtext_links, -> { embedded_media_asset }, foreign_key: :link_target
  has_many :embedding_wiki_pages, through: :dtext_links, source: :model, source_type: "WikiPage"

  delegate :frame_delays, :metadata, to: :media_metadata, allow_nil: true
  delegate :is_non_repeating_animation?, :is_greyscale?, :is_rotated?, :is_ai_generated?, :has_sound?, to: :metadata

  scope :public_only, -> { where(is_public: true) }
  scope :private_only, -> { where(is_public: false) }
  scope :without_ai_tags, -> { where.not(AITag.where("ai_tags.media_asset_id = media_assets.id").select(1).arel.exists) }
  scope :live, -> { where(status: [:processing, :active]) } # Only one asset per md5 can be live.
  scope :removed, -> { where(status: [:deleted, :expunged]) }
  scope :expired, -> { processing.where(created_at: ..4.hours.ago) }

  # Processing: The asset's files are currently being resized and distributed to the backend servers.
  # Active: The asset has been successfully uploaded and is ready to use.
  # Deleted: The asset's files have been deleted by moving them to a trash folder. They can be undeleted by moving them out of the trash folder.
  # Expunged: The asset's files have been permanently deleted.
  # Failed: The asset failed to upload. The asset may be in a partially uploaded state, with some
  #         files missing or incompletely transferred.
  enum :status, {
    processing: 100,
    active: 200,
    deleted: 300,
    expunged: 400,
    failed: 500,
  }, default: :active

  validates :md5, uniqueness: { conditions: -> { live }}, if: :md5_changed?
  validates :file_ext, inclusion: { in: FILE_TYPES, message: "File is not an image or video" }
  validates :file_key, length: { is: FILE_KEY_LENGTH }, uniqueness: true, if: :file_key_changed?
  validates :file_size, comparison: { greater_than: 0 }, if: :file_size_changed?
  validates :image_width, comparison: { greater_than: 0 }, if: :image_width_changed?
  validates :image_height, comparison: { greater_than: 0 }, if: :image_height_changed?

  before_create :initialize_file_key

  def self.prune!
    expired.update_all(status: :failed)
  end

  class Variant
    extend Memoist
    include ActiveModel::Serializers::JSON
    include ActiveModel::Serializers::Xml

    attr_reader :media_asset, :type

    delegate :id, :md5, :file_key, :storage_service, :backup_storage_service, to: :media_asset

    #: (MediaAsset media_asset, (String | Symbol) type) -> void
    def initialize(media_asset, type)
      @media_asset = media_asset
      @type = type.to_sym
    end

    def store_file!(original_file)
      file = convert_file(original_file)
      storage_service.store(file, file_path)
      backup_storage_service.store(file, file_path)
    ensure
      file&.close unless file == original_file
    end

    def trash_file!
      [storage_service, backup_storage_service].each do |service|
        service.move(file_path, "/trash/#{file_path}")
      rescue StandardError
        # If a previous failed attempt already moved the file to the trash, just make sure the original is gone.
        # Raises (with the original error as the cause) if the file isn't in the trash.
        service.open("/trash/#{file_path}").close
        service.delete(file_path)
      end
    end

    def delete_file!
      storage_service.delete(file_path)
      backup_storage_service.delete(file_path)
    end

    def open_file(&block)
      open_file!(&block)
    rescue StandardError
      nil
    end

    def open_file!(&block)
      file = storage_service.open(file_path)
      frame_delays = media_asset.frame_delays if media_asset.is_ugoira?
      MediaFile.open(file, frame_delays: frame_delays, &block)
    end

    def convert_file(media_file)
      case type
      in :"180x180"
        media_file.preview!(width, height, format: :jpeg, quality: 85)
      in :"360x360"
        media_file.preview!(width, height, format: :jpeg, quality: 85)
      in :"720x720"
        media_file.preview!(width, height, format: :webp, quality: 75)
      in :sample if media_asset.is_ugoira?
        # Open a new handle to the webm, because `store_file!` closes the file after storing it, and the ugoira still
        # uses the webm for its preview frame.
        MediaFile.open(media_file.webm.path)
      in :sample | :full if media_asset.is_static_image?
        media_file.preview!(width, height, format: :jpeg, quality: 85)
      in :original
        media_file
      end
    end

    def file_url(custom_filename = "")
      url = Danbooru.config.media_asset_file_url(self, custom_filename)
      storage_service.file_url(url)
    end

    def file_path
      Danbooru.config.media_asset_file_path(self)
    end

    # The file name of this variant.
    def file_name
      case type
      when :sample
        "sample-#{md5}.#{file_ext}"
      else
        "#{md5}.#{file_ext}"
      end
    end

    # The file extension of this variant.
    def file_ext
      case type
      in :"180x180" | :"360x360"
        "jpg"
      in :"720x720"
        "webp"
      in :sample if media_asset.is_animated?
        "webm"
      in :sample | :full if media_asset.is_static_image?
        "jpg"
      in :original
        media_asset.file_ext
      end
    end

    def max_dimensions
      case type
      when :"180x180"
        [180, 180]
      when :"360x360"
        [360, 360]
      when :"720x720"
        [720, 720]
      when :sample
        [850, nil]
      when :full
        [nil, nil]
      when :original
        [nil, nil]
      end
    end

    def dimensions
      MediaFile.scale_dimensions(media_asset.image_width, media_asset.image_height, max_dimensions[0], max_dimensions[1])
    end

    def width
      dimensions[0]
    end

    def height
      dimensions[1]
    end

    def ==(other)
      other.is_a?(Variant) && [media_asset, type] == [other.media_asset, other.type]
    end
    alias_method :eql?, :==

    def hash
      [media_asset, type].hash
    end

    def serializable_hash(*_options)
      { type: type, url: file_url, width: width, height: height, file_ext: file_ext }
    end

    memoize :file_name, :file_ext, :max_dimensions, :dimensions
  end

  concerning :SearchMethods do
    class_methods do
      def ai_tags_match(tag_string, current_user:, score_range: (50..), max_terms: MediaAssetQuery::MAX_TERMS)
        MediaAssetQuery.search(tag_string, relation: self, score_range: score_range, current_user: current_user, max_terms: max_terms)
      end

      def is_matches(value)
        case value.downcase
        when *MediaAsset.statuses.keys
          where(status: value.downcase)
        when *FILE_TYPES
          attribute_matches(value, :file_ext, :enum)
        else
          none
        end
      end

      def exif_matches(string)
        # string = File:ColorComponents=3
        if string.include?("=")
          key, value = string.split("=", 2)
          hash = { key => value }
          joins(:media_metadata).where_json_contains(MediaMetadata.arel_table[:metadata], hash)
        # string = File:ColorComponents
        else
          joins(:media_metadata).where_json_has_key(MediaMetadata.arel_table[:metadata], string)
        end
      end

      def search(params, current_user)
        q = search_attributes(params, current_user: current_user)

        if params[:metadata].present?
          q = q.joins(:media_metadata).merge(MediaMetadata.search({ metadata: params[:metadata] }, current_user))
        end

        if params[:ai_tags_match].present?
          min_score = parse_search_params!(params, min_score: :integer)[:min_score] || 50
          q = q.ai_tags_match(params[:ai_tags_match], score_range: (min_score..), current_user: current_user)
        end

        is_posted = parse_search_params!(params, is_posted: :boolean)[:is_posted]

        if is_posted == true
          # q = q.where.associated(:post)
          q = q.where(Post.where("posts.md5 = media_assets.md5").arel.exists)
        elsif is_posted == false
          # q = q.where.missing(:post)
          q = q.where.not(Post.where("posts.md5 = media_assets.md5").arel.exists)
        end

        case params[:order]
        when "id", "id_desc"
          q = q.order(id: :desc)
        when "id_asc"
          q = q.order(id: :asc)
        when "random"
          q = q.order("random()")
        else
          q = q.apply_default_order(params)
        end

        q
      end
    end
  end

  concerning :FileMethods do
    class_methods do
      # Upload a file to Danbooru. Resize and distribute it then return a MediaAsset.
      #
      # If the file has already been uploaded to Danbooru, then return the
      # existing MediaAsset. If someone else is uploading the same file at the
      # same time, wait until they're finished and return the existing
      # MediaAsset. If distributing the file fails, then mark the MediaAsset as
      # failed and raise an exception.
      #
      # This can't be called inside a transaction because the transaction will
      # fail if there's a RecordNotUnique error when the asset already exists.
      def upload!(media_file, &_block)
        media_file = MediaFile.open(media_file) unless media_file.is_a?(MediaFile)

        media_asset = create!(file: media_file, status: :processing)
        yield media_asset if block_given?

        # XXX shouldn't generate the 360x360 thumbnail twice
        task1 = Danbooru.async do
          MediaFile.open(media_file.preview!(360, 360)) { |preview| media_asset.update!(ai_tags: preview.ai_tags) } if media_asset.has_variant?(:"360x360")
        end
        task2 = Danbooru.async { media_asset.update!(media_metadata: MediaMetadata.new(file: media_file)) }
        media_asset.distribute_files!(media_file)
        task1.wait!
        task2.wait!

        media_asset.update!(status: :active)
        media_asset

      # If the file has already been uploaded, then the `create!` call will raise one of these errors.
      rescue ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
        raise if e.is_a?(ActiveRecord::RecordInvalid) && !e.record.errors.of_kind?(:md5, :taken)

        media_asset = live.find_by!(md5: media_file.md5)
        yield media_asset if block_given?

        # XXX If the asset is still being processed by another thread, wait up
        # to 30 seconds for it to finish.
        if media_asset.processing? && media_asset.created_at > 5.minutes.ago
          30.times do
            break if !media_asset.processing?
            sleep 1
            media_asset.reload
          end
        end

        # If the asset is stuck in the processing state, or if a processing asset moved to the
        # failed state, then mark the asset as failed so the user can try the upload again later.
        if !media_asset.active?
          media_asset.update!(status: :failed)
          raise Error, "Timed out while waiting for file to be processed"
        end

        media_asset
      rescue Exception => e
        # If resizing or distributing the file to the backend servers failed, then mark the asset as
        # failed so the user can try the upload again later.
        media_asset&.update!(status: :failed)

        # If the file was blocked by the sandbox, delete any of its files that were already stored, so it can't be
        # downloaded from the site. Other failed uploads keep their files.
        if media_asset && ExternalCommand::SyscallError.find_in(e)
          begin
            media_asset.delete_files!
          rescue StandardError => delete_error
            DanbooruLogger.log(delete_error, media_asset_id: media_asset.id)
          end
        end

        error = processing_error(e)
        DanbooruLogger.log(e, media_asset_id: media_asset&.id) if error.present?
        raise error || e
      end

      # Convert an error from one of the programs or services used to process files to an error that can be shown to the
      # user.
      #
      # @rbs error: Exception -- The error from processing the file.
      # @rbs return: Error? -- The error to show to the user, or nil if the error is unexpected.
      def processing_error(error)
        # Errors raised by `parallel_each`, like when generating variants.
        error = error.errors.first if error.is_a?(Concurrent::MultipleErrors)

        case error
        when FFmpeg::TimeoutError
          Error.new("Video took too long to process")
        when FFmpeg::Error
          Error.new("Video couldn't be processed")
        when MediaFile::Image::TimeoutError, AutotaggerClient::Error
          Error.new(error.message)
        when MediaFile::Image::Error
          Error.new("Image couldn't be processed")
        when ExternalCommand::TimeoutError
          Error.new("File took too long to process")
        when ExternalCommand::SyscallError, Danbooru::Archive::Error
          Error.new("File couldn't be processed")
        end
      end

      # If `error` is because a program called a blocked syscall while processing `media_file`, log who did it and save
      # a copy of the file in quarantine, because the file may be an attempt to exploit the program. The details are
      # escaped, so they can't add fake lines to the log.
      #
      # @rbs error: Exception -- The error from processing the file.
      # @rbs media_file: MediaFile? -- The file.
      # @rbs user: User -- The user who uploaded or searched for the file.
      # @rbs action: String -- What the user was doing, like "Upload #123".
      # @rbs **details: untyped -- Other things to log, like the source URL.
      def handle_blocked_file(error, media_file:, user:, action:, **details)
        blocked_error = ExternalCommand::SyscallError.find_in(error)
        return if blocked_error.nil?

        begin
          quarantine_path = media_file&.quarantine!
        rescue StandardError => e
          DanbooruLogger.log(e, action:, md5: media_file&.md5)
          quarantine_path = "failed to save: #{e.message}"
        end

        details = details.compact.map { |name, value| "#{name}: #{value.to_s.truncate(500).inspect}" }
        file_details = ["md5: #{media_file&.md5}", "type: #{media_file&.file_ext}", "size: #{media_file&.file_size}", "quarantined file: #{quarantine_path}"]
        Rails.logger.error("#{action} by user ##{user.id} (#{user.name}) was blocked by the sandbox: #{blocked_error.message} (#{(details + file_details).join(", ")})")
      end

      def validate_media_file!(media_file, uploader)
        if !media_file.mime_type.to_s.in?(FILE_MIME_TYPES)
          raise Error, "File is not an image or video"
        elsif media_file.is_flash?
          raise Error, "Flash files are not supported"
        # Check the file size before reading the file. Reading the dimensions only decodes images that are within the
        # limits checked below (see `MediaFile::Image.read!`).
        elsif media_file.file_size > MAX_FILE_SIZE
          raise Error, "File size too large (size: #{media_file.file_size.to_fs(:human_size)}; max size: #{MAX_FILE_SIZE.to_fs(:human_size)})"
        # Check the frame count before the dimensions, because getting a video's dimensions requires reading every frame.
        elsif media_file.is_video? && media_file.packet_count > FFmpeg::MAX_PACKET_COUNT
          raise Error, "Video has too many frames (max: #{FFmpeg::MAX_PACKET_COUNT})"
        end

        # Read the file and its metadata at the same time, because both start an external program. Wait for both
        # before checking them, so neither is still running if a check fails.
        reads = [Danbooru.async { media_file.dimensions }, Danbooru.async { media_file.exif_metadata }]
        reads.each(&:wait)
        reads.each(&:value!)

        # These are the same limits `bin/image` checks before decoding an image (see `within_limits?`). Change both together.
        [media_file.dimensions, media_file.raw_dimensions].uniq.each do |width, height|
          resolution = width.to_i * height.to_i

          if resolution > MAX_IMAGE_RESOLUTION
            raise Error, "Image resolution is too large (resolution: #{(resolution / 1_000_000.0).round(1)} megapixels (#{width}x#{height}); max: #{MAX_IMAGE_RESOLUTION / 1_000_000} megapixels)"
          elsif width.to_i > MAX_IMAGE_WIDTH
            raise Error, "Image width is too large (width: #{width}; max width: #{MAX_IMAGE_WIDTH})"
          elsif height.to_i > MAX_IMAGE_HEIGHT
            raise Error, "Image height is too large (height: #{height}; max height: #{MAX_IMAGE_HEIGHT})"
          end
        end

        if media_file.in_memory_size > MAX_IN_MEMORY_SIZE && media_file.is_ugoira?
          raise Error, "Ugoira is too large to decode"
        elsif media_file.in_memory_size > MAX_IN_MEMORY_SIZE
          raise Error, "Image is too large to decode"
        elsif media_file.file_ext == :webp && media_file.resolution > MAX_WEBP_RESOLUTION
          raise Error, "Image is too large to decode (resolution: #{(media_file.resolution / 1_000_000.0).round(1)} megapixels (#{media_file.width}x#{media_file.height}); max: #{MAX_WEBP_RESOLUTION / 1_000_000} megapixels)"
        # Check the metadata before `is_supported?`, which needs the metadata to check AVIFs.
        elsif media_file.exif_metadata["Danbooru:ExifToolError"].present?
          raise Error, "File has too much metadata"
        elsif !media_file.is_supported?
          raise Error, "File type is not supported"
        elsif media_file.is_corrupt?
          raise Error, "File is corrupt"
        # Checked after `is_corrupt?`, because corrupt files often have no dimensions, and "corrupt" is the better error.
        elsif media_file.width.to_i <= 0 || media_file.height.to_i <= 0
          raise Error, "Couldn't read the file's dimensions"
        elsif media_file.width < MIN_IMAGE_SIZE || media_file.height < MIN_IMAGE_SIZE
          raise Error, "File dimensions are too small (size: #{media_file.width}x#{media_file.height}; min size: #{MIN_IMAGE_SIZE}x#{MIN_IMAGE_SIZE})"
        elsif media_file.duration.to_i > MAX_VIDEO_DURATION && !uploader.is_admin?
          raise Error, "File duration must be less than #{MAX_VIDEO_DURATION} seconds"
        end
      rescue MediaFile::Ugoira::Error => e
        raise Error, e.message
      rescue StandardError => e
        error = processing_error(e)
        DanbooruLogger.log(e) if error.present?
        raise error || e
      end
    end

    def removed?
      deleted? || expunged?
    end

    # The file's MIME type.
    def mime_type #: Mime::Type
      Mime::Type.lookup_by_extension(file_ext)
    end

    def file=(file_or_path)
      media_file = file_or_path.is_a?(MediaFile) ? file_or_path : MediaFile.open(file_or_path)

      self.md5 = media_file.md5
      self.pixel_hash = media_file.pixel_hash
      self.file_ext = media_file.file_ext
      self.file_size = media_file.file_size
      self.image_width = media_file.width
      self.image_height = media_file.height
      self.duration = media_file.duration
    end

    def regenerate!(metadata: true, files: true, ai_tags: true)
      with_lock do
        original.open_file! do |original_file|
          regenerate_metadata!(original_file) if metadata
          regenerate_files!(original_file) if files
        end

        regenerate_ai_tags! if ai_tags
      end
    end

    # Regenerate all metadata for the asset, including the md5, width, height, file size, file ext,
    # duration, and EXIF metadata, both on the media asset and on the post. This may change the tags
    # as well if the new metadata causes automatic tags to be recalculated.
    def regenerate_metadata!(original_file)
      update!(file: original_file)
      media_metadata.update!(file: original_file)

      if saved_changes? && post.present?
        CurrentUser.scoped(User.system) do
          post.update!(md5: md5, file_ext: file_ext, file_size: file_size, image_width: image_width, image_height: image_height)
        end
      end
    end

    # Regenerate all thumbnail and sample image files for the asset.
    def regenerate_files!(original_file)
      distribute_files!(original_file, variants: variants.without(original))
      purge_cached_urls!
      post&.update_iqdb
    end

    # Purge all image URLs from Cloudflare.
    def purge_cached_urls!
      urls = variants.map(&:file_url)
      urls += [post.tagged_file_url(tagged_filenames: true), post.tagged_large_file_url(tagged_filenames: true)] if post.present?

      CloudflareService.new.purge_cache(urls.uniq)
    end

    # Regenerate the AI tags for the asset. This is based on the 360x360 thumbnail, so the files
    # should be regenerated first in case the thumbnail changed.
    def regenerate_ai_tags!
      ai_tags.each(&:destroy!)
      update!(ai_tags: generate_ai_tags)
    end

    def generate_ai_tags
      return [] if !has_variant?("360x360")

      variant("360x360").open_file! do |media_file|
        media_file.ai_tags
      end
    end

    def expunge!(current_user, log: true)
      with_lock do
        delete_files!
        purge_cached_urls!
        delete_failed_duplicates!
        update!(status: :expunged)
        ModAction.log("expunged media asset ##{id} (md5=#{md5})", :media_asset_expunge, subject: self, user: current_user) if log
      end
    rescue StandardError
      update!(status: :failed)
      raise
    end

    def trash!(current_user, log: true)
      with_lock do
        unshared_variants.each(&:trash_file!)
        purge_cached_urls!
        delete_failed_duplicates!
        update!(status: :deleted)
        ModAction.log("deleted media asset ##{id} (md5=#{md5})", :media_asset_delete, subject: self, user: current_user) if log
      end
    rescue StandardError
      update!(status: :failed)
      raise
    end

    # Failed uploads keep their files, so delete the ones from earlier attempts to upload the same image too.
    def delete_failed_duplicates!
      # This asset's own files were just deleted, and some storage managers fail when deleting a missing file.
      excluded_paths = [self, *duplicates.live].flat_map(&:variants).map(&:file_path)

      duplicates.failed.find_each do |asset|
        other_variants = asset.variants.reject { |variant| variant.file_path.in?(excluded_paths) }
        next if other_variants.empty?

        other_variants.each(&:delete_file!)
        asset.purge_cached_urls!
      end
    end

    def delete_files!
      unshared_variants.each(&:delete_file!)
    end

    # Other uploads of the same image.
    def duplicates #: MediaAsset::ActiveRecord_Relation
      MediaAsset.where(md5: md5).excluding(self)
    end

    # The variants whose files aren't used by another upload of the same image. Failed uploads don't count, since their
    # files are deleted along with the asset's.
    def unshared_variants #: Array[Variant]
      shared_paths = duplicates.live.flat_map(&:variants).map(&:file_path)
      variants.reject { |variant| variant.file_path.in?(shared_paths) }
    end

    def distribute_files!(media_file, variants: self.variants)
      variants.parallel_each do |variant|
        variant.store_file!(media_file)
      end
    end

    def storage_service
      Danbooru.config.storage_manager
    end

    def backup_storage_service
      Danbooru.config.backup_storage_manager
    end
  end

  concerning :VariantMethods do
    def original
      variant(:original)
    end

    def variant(type)
      return nil unless has_variant?(type)
      Variant.new(self, type)
    end

    def has_variant?(type)
      variant_types.include?(type.to_sym)
    end

    def variants
      variant_types.map { |type| variant(type) }
    end

    def variant_types
      variants = [] #: Array[Symbol]
      variants = %i[180x180 360x360 720x720] unless is_flash?
      variants << :sample if is_ugoira? || (is_static_image? && image_width > LARGE_IMAGE_WIDTH)
      variants << :full if (is_webp? || is_avif?) && is_static_image?
      variants << :original
      variants
    end
  end

  concerning :FileTypeMethods do
    def is_image?
      file_ext.in?(%w[jpg png gif webp avif])
    end

    def is_static_image?
      is_image? && !is_animated?
    end

    def is_webp?
      file_ext == "webp"
    end

    def is_avif?
      file_ext == "avif"
    end

    def is_video?
      file_ext.in?(%w[webm mp4])
    end

    def is_ugoira?
      file_ext == "zip"
    end

    def is_flash?
      file_ext == "swf"
    end

    def is_animated?
      duration.present?
    end

    def is_animated_gif?
      is_animated? && file_ext == "gif"
    end

    def is_animated_png?
      is_animated? && file_ext == "png"
    end

    def is_animated_webp?
      is_animated? && file_ext == "webp"
    end
  end

  concerning :RatingMethods do
    # A hash of AI ratings ('g', 's', 'q', or 'e') with their scores.
    def ai_ratings #: Hash[String, Integer]
      ratings = ai_tags.includes(:tag).select { |ai| ai.tag.name.starts_with?("rating:") }
      ratings.to_h { |ai_tag| [ai_tag.tag.name.delete_prefix("rating:"), ai_tag.score] }
    end

    # The highest confidence AI rating, along with its score.
    def ai_rating #: [String, Integer]
      ai_ratings.max_by(&:second) || [Post::RATINGS.keys.first, 0]
    end

    # g => 0, s => 1, q => 2, e => 3
    def ai_rating_id
      Post::RATINGS.keys.index(ai_rating.first)
    end

    def pretty_ai_rating
      Post::RATINGS.fetch(ai_rating.first)
    end

    def is_ai_nsfw?
      ai_rating.first.in?(%w[q e])
    end

    # @rbs tags: String
    def ai_tags_match?(tags)
      MediaAsset.where(id: id).ai_tags_match(tags, current_user: User.system, max_terms: PostQuery::Parser::MAX_TERMS).exists?
    end
  end

  def source_urls
    urls = upload_media_assets.limit(10).map do |uma|
      Source::URL.page_url(uma.source_url) || Source::URL.page_url(uma.page_url) || uma.page_url || uma.source_url
    end

    urls += [post.normalized_source] if post&.normalized_source.present?

    urls.compact.select do |url|
      url.match?(%r{\Ahttps?://}i) && Source::URL.parse(url)&.recognized?
    end.uniq
  end

  # Doesn't check whether the key is already taken, because keys are long enough that they'll never collide in practice.
  #
  # @rbs return: String -- A random base62 key, like "iuQRl7d7nX2b".
  def self.generate_file_key
    SecureRandom.alphanumeric(FILE_KEY_LENGTH)
  end

  def initialize_file_key
    self.file_key = MediaAsset.generate_file_key
  end

  def self.available_includes
    %i[post media_metadata ai_tags dtext_links embedding_wiki_pages]
  end
end
