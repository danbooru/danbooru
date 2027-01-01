# frozen_string_literal: true

class Upload < ApplicationRecord
  extend Memoist

  class Error < StandardError; end

  # The list of allowed archive file types.
  ARCHIVE_FILE_TYPES = %i[zip rar 7z]

  # The maximum number of files allowed per upload. If you change this, you should also change `RACK_MULTIPART_FILE_LIMIT` in config/puma.rb.
  MAX_FILES_PER_UPLOAD = 100

  # The maximum number of images allowed per source upload. Higher than MAX_FILES_PER_UPLOAD because Pixiv posts can have up to 200 images.
  MAX_IMAGES_PER_SOURCE_UPLOAD = 200

  # The maximum number of 'pending' or 'processing' media assets a single user can have at once.
  MAX_QUEUED_ASSETS = 250

  attr_accessor :files

  belongs_to :uploader, class_name: "User"
  has_many :upload_media_assets, -> { order(:id) }, dependent: :destroy
  has_many :media_assets, through: :upload_media_assets
  has_many :posts, through: :media_assets

  # Decode percent-encoded Unicode characters in the URL
  normalizes :source, with: ->(url) { Danbooru::URL.parse(url)&.to_normalized_s.presence || url }
  normalizes :error, with: ->(error) { error.truncate_bytes(2000) }

  validate :validate_source, if: :source_changed?
  validates :referer_url, length: { maximum: 2000 }, allow_nil: true, if: :referer_url_changed?
  validates :referer_url, format: { with: %r{\Ahttps?://}i, message: "is not a valid URL" }, allow_blank: true, if: :referer_url_changed?
  validate :validate_file_and_source, on: :create
  validate :validate_uploader_is_not_limited, on: :create
  validates :files, uploaded_filename: true, on: :create
  validate :validate_archive_files, on: :create # Last, because it's the slowest.

  after_create :async_process_upload!

  enum :status, {
    pending: "pending",
    processing: "processing",
    completed: "completed",
    error: "error",
  }, instance_methods: false, default: :pending

  scope :failed, -> { error }
  scope :expired, -> { processing.where(created_at: ..4.hours.ago) }

  # @rbs error: Exception -- The error from processing a file.
  # @rbs return: String -- The message to show to the user. Unexpected errors get a generic message, so that they don't
  #   expose internal details.
  def self.error_message(error)
    # Errors raised before the file is validated, like when building a Pixiv ugoira, haven't been converted yet.
    error = MediaAsset.processing_error(error) || error
    expected_error?(error) ? error.message : "Unexpected error while processing the file"
  end

  # @rbs error: Exception -- The error from processing a file.
  # @rbs return: bool -- True if the error is one we raise on purpose, like for an invalid file or a failed
  #   download, so its message is safe to show to users.
  def self.expected_error?(error)
    [Upload::Error, MediaAsset::Error, Danbooru::Http::Error, ActiveRecord::RecordInvalid].any? { error.is_a?(it) }
  end

  def self.prune!
    expired.update_all(status: "error", error: "Stuck processing for more than 4 hours")
  end

  concerning :StatusMethods do
    def is_pending?
      status == "pending"
    end

    def is_processing?
      status == "processing"
    end

    def is_completed?
      status == "completed"
    end

    def is_errored?
      status == "error"
    end

    def is_finished?
      is_completed? || is_errored?
    end
  end

  concerning :ValidationMethods do
    def validate_source
      if source.to_s.length > 2000
        errors.add(:source, "is too long (maximum is 2000 characters)")
      elsif source.present? && (!source.match?(%r{\Ahttps?://}i) || Danbooru::URL.parse(source).nil?)
        errors.add(:source, "is not a valid URL")
      end
    end

    def validate_file_and_source
      if files.present? && source.present?
        errors.add(:base, "Can't give both a file and a source")
      elsif files.blank? && source.blank?
        errors.add(:base, "No file or source given")
      end
    end

    def validate_uploader_is_not_limited
      queued_asset_count = uploader.upload_media_assets.unfinished.count

      if queued_asset_count > MAX_QUEUED_ASSETS
        errors.add(:base, "You have too many images queued for upload (queued: #{queued_asset_count}; limit: #{MAX_QUEUED_ASSETS}). Try again later.")
      end
    end

    def validate_archive_files
      # Don't read the archives if the upload is already invalid, because reading them starts a process for them.
      return if files.blank? || errors.any?

      begin
        Danbooru::Archive.list!(archive_files.map(&:first))
      rescue Danbooru::Archive::Error => e
        errors.add(:base, "#{archive_files.map { |_archive, filename| "'#{filename}'" }.to_sentence} couldn't be read (#{e.message})")
        return
      rescue ExternalCommand::SyscallError => e
        handle_blocked_archives(e, archive_files, action: "Upload")
        errors.add(:base, "#{archive_files.map { |_archive, filename| "'#{filename}'" }.to_sentence} couldn't be read (#{Danbooru::Archive::INVALID_ARCHIVE})")
        return
      end

      invalid_archive = false

      archive_files.each do |archive, filename|
        if !archive.file_ext.in?(ARCHIVE_FILE_TYPES)
          errors.add(:base, "'#{filename}' is not a supported file type")
        elsif archive.file_count == 0
          errors.add(:base, "'#{filename}' doesn't contain any files")
        elsif archive.exists? { |_, count| count > MAX_FILES_PER_UPLOAD }
          # XXX Potential zip bomb containing thousands of files; don't process it any further.
          errors.add(:base, "'#{filename}' contains too many files (max #{MAX_FILES_PER_UPLOAD} files per upload)")
          next
        # The sizes come from the archive's headers, but extracting fails if a file is bigger than its header says.
        elsif archive.uncompressed_size > MediaAsset::MAX_FILE_SIZE
          errors.add(:base, "'#{filename}' is too large (uncompressed size: #{archive.uncompressed_size.to_fs(:human_size)}; max size: #{MediaAsset::MAX_FILE_SIZE.to_fs(:human_size)})")
        elsif archive.entries.any?(&:pathname_too_long?)
          errors.add(:base, "'#{filename}' contains a path that's too long (max #{Danbooru::Archive::MAX_PATHNAME_SIZE} bytes)")
        elsif (entry = archive.entries.find { |entry| entry.pathname.starts_with?("/") })
          errors.add(:base, "'#{entry.pathname}' in '#{filename}' can't start with '/'")
        elsif (entry = archive.entries.find(&:directory_traversal?))
          errors.add(:base, "'#{entry.pathname}' in '#{filename}' can't contain '..' components")
        elsif (entry = archive.entries.find { |entry| !entry.file? && !entry.directory? })
          errors.add(:base, "'#{entry.pathname}' in '#{filename}' isn't a regular file")
        end
      rescue Danbooru::Archive::Error => e
        invalid_archive = true
        errors.add(:base, "'#{filename}' couldn't be read (#{e.message})")
      end

      # The file count of an invalid archive is unknown.
      return if invalid_archive

      total_files = archive_files.map(&:first).sum(&:file_count) + (files.size - archive_files.size)
      if total_files > MAX_FILES_PER_UPLOAD
        errors.add(:base, "Can't upload more than #{MAX_FILES_PER_UPLOAD} files at a time (total: #{total_files})")
      end

      # Each archive is limited to the max file size, but they're also limited together, so an upload with many
      # archives can't extract much more data than the upload itself.
      total_size = archive_files.map(&:first).sum(&:uncompressed_size)
      if archive_files.size > 1 && total_size > MediaAsset::MAX_FILE_SIZE
        errors.add(:base, "The archives are too large (uncompressed size: #{total_size.to_fs(:human_size)}; max size: #{MediaAsset::MAX_FILE_SIZE.to_fs(:human_size)})")
      end
    end
  end

  def self.ai_tags_match(tag_string, current_user:, score_range: (50..))
    upload_media_assets = MediaAssetQuery.search(tag_string, relation: UploadMediaAsset.joins(:media_asset), foreign_key: :media_asset_id, score_range: score_range, current_user: current_user)
    where(upload_media_assets.where("upload_media_assets.upload_id = uploads.id").arel.exists)
  end

  def self.any_source_matches(source)
    upload_media_assets = UploadMediaAsset.where_ilike(:source_url, source)
    q = where_ilike(:source, source)
    q = q.or(where_ilike(:referer_url, source))
    q = q.or(where(upload_media_assets.where("upload_media_assets.upload_id = uploads.id").arel.exists))
    q
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    if params[:ai_tags_match].present?
      min_score = parse_search_params!(params, min_score: :integer)[:min_score] || 50
      q = q.ai_tags_match(params[:ai_tags_match], score_range: (min_score..), current_user: current_user)
    end

    parsed = parse_search_params!(params, any_source_matches: :string, is_posted: :boolean)

    if parsed[:is_posted] == true
      q = q.where.not(id: Upload.where.missing(:posts))
    elsif parsed[:is_posted] == false
      q = q.where(id: Upload.where.missing(:posts))
    end

    if parsed[:any_source_matches]
      q = q.any_source_matches(parsed[:any_source_matches])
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

  def async_process_upload!
    if files.present?
      process_upload!
    elsif source.present?
      ProcessUploadJob.perform_later(self)
    else
      raise "No file or source given" # Should never happen
    end
  end

  def process_upload!
    update!(status: "processing")

    if files.present?
      process_file_upload!
    elsif source.present?
      process_source_upload!
    else
      raise Error, "No file or source given" # Should never happen
    end
  rescue Exception => e
    DanbooruLogger.log(e, expected: Upload.expected_error?(e), upload_id: id)
    update!(status: "error", error: Upload.error_message(e))
  end

  def process_source_upload!
    page_url = source_extractor.page_url
    image_urls = source_extractor.image_urls

    if image_urls.empty?
      raise Error, "#{source} doesn't contain any images"
    elsif image_urls.size > MAX_IMAGES_PER_SOURCE_UPLOAD
      raise Error, "#{source} has too many images (images: #{image_urls.size}; max: #{MAX_IMAGES_PER_SOURCE_UPLOAD})"
    end

    upload_media_assets = image_urls.map do |image_url|
      UploadMediaAsset.new(upload: self, source_url: image_url, page_url: page_url, media_asset: nil)
    end

    # Lock the uploader so concurrent uploads can't all pass the queued assets check at once.
    uploader.with_lock do
      queued_asset_count = uploader.upload_media_assets.unfinished.count
      if queued_asset_count + upload_media_assets.size > MAX_QUEUED_ASSETS
        raise Error, "You have too many images queued for upload (queued: #{queued_asset_count}; new: #{upload_media_assets.size}; limit: #{MAX_QUEUED_ASSETS}). Try again later."
      end

      update!(media_asset_count: upload_media_assets.size)
      upload_media_assets.each(&:save!)
    end
  end

  def process_file_upload!
    tmpdirs = [] #: Array[String]

    upload_media_assets = uploaded_files.flat_map do |file, original_filename|
      if file.is_a?(Danbooru::Archive)
        begin
          tmpdir, extracted_files = file.extract!
        rescue Danbooru::Archive::Error => e
          raise Error, "'#{original_filename}' couldn't be extracted (#{e.message})"
        rescue ExternalCommand::SyscallError => e
          handle_blocked_archives(e, [[file, original_filename]], action: "Upload ##{id}")
          raise Error, "'#{original_filename}' couldn't be extracted (#{Danbooru::Archive::INVALID_ARCHIVE})"
        end
        tmpdirs << tmpdir

        Danbooru.natural_sort_by(extracted_files, &:last).map do |path, name|
          UploadMediaAsset.new(upload: self, file: path, source_url: "file://#{original_filename}/#{name}") # "file://foo.zip/foo/1.jpg"
        end
      else
        UploadMediaAsset.new(upload: self, file: file, source_url: "file://#{original_filename}")
      end
    end

    transaction do
      update!(media_asset_count: upload_media_assets.size)
      upload_media_assets.each(&:save!)
    end
  ensure
    tmpdirs.each { |tmpdir| FileUtils.rm_rf(tmpdir) }
  end

  # The list of files uploaded from disk, with their filenames.
  def uploaded_files
    files.map do |_index, file|
      if FileTypeDetector.new(file.tempfile).file_ext.in?(ARCHIVE_FILE_TYPES)
        # Only read one more file than the limit, enough to tell if the archive has too many files.
        [Danbooru::Archive.open!(file.tempfile, max_entries: MAX_FILES_PER_UPLOAD + 1), file.original_filename]
      else
        [MediaFile.open(file.tempfile), file.original_filename]
      end
    end
  end

  # Log and quarantine the archives if bin/archive was killed by the sandbox, because they may be an attempt to exploit
  # libarchive or rubyzip. When several archives are listed by one process, all of them are quarantined, because we
  # don't know which one did it.
  #
  # @rbs error: ExternalCommand::SyscallError -- The error from bin/archive.
  # @rbs archives: Array[[Danbooru::Archive, String]] -- The archives bin/archive was reading, with their filenames.
  # @rbs action: String -- What the user was doing, like "Upload #123".
  def handle_blocked_archives(error, archives, action:)
    archives.each do |archive, filename|
      MediaAsset.handle_blocked_file(error, media_file: MediaFile.new(archive.file), user: uploader, action:, source: "file://#{filename}")
    end
  end

  # The list of archive files uploaded from disk, with their filenames.
  def archive_files
    uploaded_files.select do |file, _original_filename|
      file.is_a?(Danbooru::Archive)
    end
  end

  def source_extractor
    return nil if source.blank?
    Source::Extractor.find(source, referer_url, fetch_unknown_sites: true)
  end

  def self.available_includes
    [:uploader, :upload_media_assets, :media_assets, :posts]
  end

  memoize :source_extractor, :archive_files, :uploaded_files
end
