# frozen_string_literal: true

class UploadMediaAsset < ApplicationRecord
  extend Memoist

  attr_accessor :file

  belongs_to :upload
  belongs_to :media_asset, optional: true
  belongs_to :user, default: -> { upload.uploader }
  has_one :post, through: :media_asset

  after_create :async_process_upload!
  after_save :update_upload_status, if: -> { saved_change_to_status? && finished? }

  normalizes :error, with: ->(error) { error.truncate_bytes(10_000) }

  # XXX there are ~150 old assets with blank source urls because the source went bad id before the image url could be saved.
  validates :source_url, format: { with: %r{\A(https?|file)://}i, message: "is not a valid URL" }
  validates :page_url, format: { with: %r{\A(https?)://}i, message: "is not a valid URL" }, allow_nil: true

  enum :status, {
    pending: 0,
    processing: 100,
    active: 200,
    failed: 300,
  }, default: :pending

  scope :unfinished, -> { where(status: %w[pending processing]) }
  scope :finished, -> { where(status: %w[active failed]) }
  scope :expired, -> { unfinished.where(created_at: ..4.hours.ago) }

  def self.prune!
    expired.update_all(status: :failed, error: "Stuck processing for more than 4 hours")
  end

  def self.is_matches(value)
    case value.downcase
    when *UploadMediaAsset.statuses.keys
      where(status: value.downcase)
    when *MediaAsset::FILE_TYPES
      attribute_matches(value, MediaAsset.arel_table[:file_ext], :enum)
    else
      none
    end
  end

  def self.exif_matches(string)
    merge(MediaAsset.exif_matches(string))
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    if params[:is_posted].to_s.truthy?
      q = q.where.associated(:post)
    elsif params[:is_posted].to_s.falsy?
      q = q.where.missing(:post)
    end

    case params[:order]
    when "id_desc"
      q.order(id: :desc)
    when "id_asc"
      q.order(id: :asc)
    else
      q.apply_default_order(params)
    end
  end

  def loading?
    pending? || processing?
  end

  def finished?
    active? || failed?
  end

  def file_upload?
    # XXX in production there are ~150 old assets with blank source urls because the source went bad id before the image url could be saved.
    source_url.starts_with?("file://") || source_url.blank?
  end

  # Only warn about bad links for sites with an extractor, since otherwise it's not possible to upload the page instead.
  def bad_link?
    parsed_canonical_url&.class&.extractors.present? && parsed_canonical_url.bad_link?
  end

  def image_sample?
    parsed_source_url&.image_sample?
  end

  # The source of the post after upload. This is either the image URL, if the image URL is convertible to a page URL
  # (e.g. Pixiv), or the page URL if it's not (e.g. Twitter).
  memoize def canonical_url
    if file_upload?
      source_url

    # If the source is an image URL that is convertible to a page URL, then use the image URL as the post source.
    elsif Source::URL.page_url(source_url).present?
      source_url

    # If a better page URL can be found by the extractor (potentially with an API call), then use that as the source.
    elsif source_extractor&.page_url.present?
      source_extractor.page_url

    # If we can't find any better page URL, then just use the one we already have.
    elsif page_url.present?
      page_url

    # Otherwise if we can't find a page URL at all, then just use the image URL.
    else
      source_url
    end
  end

  memoize def parsed_source_url
    Source::URL.parse(source_url) unless file_upload?
  end

  memoize def parsed_canonical_url
    Source::URL.parse(canonical_url) unless file_upload?
  end

  memoize def source_extractor
    Source::Extractor.find(source_url, page_url, fetch_unknown_sites: true) unless file_upload?
  end

  # Calls `process_upload!`
  def async_process_upload!
    if file.present?
      storage_service.store(file, staged_file_path)
    end
    ProcessUploadMediaAssetJob.perform_later(self)
  end

  def process_upload!
    update!(status: :processing)

    if file.present?
      media_file = MediaFile.open(file)
    elsif file_upload?
      staged_file = storage_service.open(staged_file_path)
      media_file = MediaFile.open(staged_file)
    else
      media_file = source_extractor.download_file!(source_url)
    end

    MediaAsset.validate_media_file!(media_file, upload.uploader)
    MediaAsset.upload!(media_file) do |media_asset|
      update!(media_asset: media_asset)
    end

    update!(status: :active)
  rescue Exception => e
    MediaAsset.handle_blocked_file(e, media_file:, user:, action: "Upload ##{upload_id}", source: source_url, page: page_url)
    DanbooruLogger.log(e, expected: Upload.expected_error?(e), upload_id:, upload_media_asset_id: id)
    update!(status: :failed, error: Upload.error_message(e))
  ensure
    media_file&.close
    storage_service.delete(staged_file_path) if file_upload?
  end

  def storage_service
    Danbooru.config.storage_manager
  end

  def staged_file_path
    "tmp/upload-media-asset/#{id}"
  end

  def update_upload_status
    upload.with_lock do
      if upload.upload_media_assets.all?(&:failed?)
        error, *other_errors = upload.upload_media_assets.map(&:error).uniq
        error = "#{error} (and #{other_errors.size} other #{"error".pluralize(other_errors.size)})" if other_errors.present?
        upload.update!(status: "error", error: error)
      elsif upload.upload_media_assets.all?(&:finished?)
        upload.update!(status: "completed")
      end
    end
  end
end
