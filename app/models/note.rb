# frozen_string_literal: true

class Note < ApplicationRecord
  MAX_NOTES_PER_POST = 1200
  MAX_NOTES_LENGTH_PER_POST = 100_000
  MIN_NOTE_SIZE = 10

  attr_accessor :html_id

  belongs_to :post
  has_many :versions, -> { order("note_versions.id ASC") }, class_name: "NoteVersion", dependent: :destroy
  # The post is already locked if it has unsaved changes, because it's being replaced.
  before_validation(except_on: [:preview, :rate_limit]) { post.lock! if post && !post.changed? }
  normalizes :body, with: ->(body) { body.to_s.unicode_normalize(:nfc).normalize_whitespace(eol: "\r\n").strip }

  validates :x, presence: true
  validates :y, presence: true
  validates :width, presence: true
  validates :height, presence: true
  validates :x, numericality: { only_integer: true, allow_nil: true }, if: :x_changed?
  validates :y, numericality: { only_integer: true, allow_nil: true }, if: :y_changed?
  validates :width, numericality: { only_integer: true, allow_nil: true }, if: :width_changed?
  validates :height, numericality: { only_integer: true, allow_nil: true }, if: :height_changed?
  validates :post_id, numericality: { only_integer: true, allow_nil: true }, if: :post_id_changed?
  validates :is_active, inclusion: { in: [true, false] }
  validate :validate_note_size, if: -> { new_record? || width_changed? || height_changed? }
  validates :body, visible_string: true, length: { maximum: 5000 }, if: -> { new_record? || body_changed? }
  validate :validate_body_html, if: -> { new_record? || body_changed? }, except_on: :rate_limit # Don't parse the HTML until after the rate limit is checked.
  validate :validate_body_tags, if: -> { new_record? || body_changed? }, except_on: [:rate_limit, :copy, :preview]
  validate :validate_note_within_image
  validate :validate_post_can_have_notes, on: :create
  validate :validate_notes_per_post, if: -> { is_active? && (new_record? || is_active_changed?) }, except_on: :preview
  validate :validate_notes_length_per_post, if: -> { is_active? && (new_record? || is_active_changed? || body_changed?) }, except_on: :preview
  after_save :update_post
  after_save :create_version

  scope :active, -> { where(is_active: true) }

  module SearchMethods
    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      q.apply_default_order(params)
    end
  end

  extend SearchMethods

  def validate_note_within_image
    return if post.blank? || x.nil? || y.nil? || width.nil? || height.nil?

    if x < 0 || y < 0 || (x > post.image_width) || (y > post.image_height) || width < 0 || height < 0 || (x + width > post.image_width) || (y + height > post.image_height)
      errors.add(:note, "must be inside the image")
    end
  end

  # Notes must be at least 10x10, or the size of the whole image if the image is smaller than that.
  def validate_note_size
    min_width = [MIN_NOTE_SIZE, post&.image_width].compact.min
    min_height = [MIN_NOTE_SIZE, post&.image_height].compact.min

    errors.add(:width, "must be at least #{min_width} pixels") if width.present? && width < min_width
    errors.add(:height, "must be at least #{min_height} pixels") if height.present? && height < min_height
  end

  def validate_body_html
    return if errors[:body].any? # Don't parse bodies that are too long.

    NoteSanitizer.parse!(body)
  rescue NoteSanitizer::Error => e
    errors.add(:body, e.message)
  end

  def validate_body_tags
    return if errors[:body].any?
    return if persisted? && body == Note.normalize_value_for(:body, body_in_database) # Old notes may not be normalized.

    tag_errors = NoteSanitizer.tag_errors(body)
    errors.add(:body, "has unclosed or mismatched HTML tags: #{tag_errors.first(5).map { |error| error.truncate(20) }.join(", ")}") if tag_errors.any?
  end

  def validate_post_can_have_notes
    errors.add(:post, "cannot have notes") if post.present? && !post.can_have_notes?
  end

  def validate_notes_per_post
    return if post.blank?

    errors.add(:post, "can't have more than #{MAX_NOTES_PER_POST} notes") if post.notes.active.where.not(id: id).count >= MAX_NOTES_PER_POST
  end

  def validate_notes_length_per_post
    return if post.blank? || body.nil?

    length = body.size + post.notes.active.where.not(id: id).sum("length(notes.body)")
    errors.add(:post, "can't have more than #{MAX_NOTES_LENGTH_PER_POST} characters of notes in total") if length > MAX_NOTES_LENGTH_PER_POST
  end

  def rescale!(x_scale, y_scale)
    scale(x_scale, y_scale, post.image_width, post.image_height)
    save!
  end

  # Scale the note by the given ratios, keeping it at least the minimum size and inside an image of the given size.
  #
  #: (Float x_scale, Float y_scale, Integer image_width, Integer image_height) -> untyped
  def scale(x_scale, y_scale, image_width, image_height)
    self.width = (width * x_scale).round.clamp([MIN_NOTE_SIZE, image_width].min, image_width)
    self.height = (height * y_scale).round.clamp([MIN_NOTE_SIZE, image_height].min, image_height)
    self.x = (x * x_scale).round.clamp(0, image_width - width)
    self.y = (y * y_scale).round.clamp(0, image_height - height)
  end

  def update_post
    if saved_changes?
      if post.notes.active.exists?
        post.update_columns(last_noted_at: updated_at)
      else
        post.update_columns(last_noted_at: nil)
      end
    end
  end

  def create_version(updater: CurrentUser.user)
    return unless saved_change_to_versioned_attributes?

    if merge_version?(updater.id)
      merge_version
    else
      Note.where(id: id).update_all("version = coalesce(version, 0) + 1")
      reload
      create_new_version(updater.id)
    end
  end

  def saved_change_to_versioned_attributes?
    new_record? || saved_change_to_x? || saved_change_to_y? || saved_change_to_width? || saved_change_to_height? || saved_change_to_is_active? || saved_change_to_body?
  end

  def create_new_version(updater_id)
    versions.create(
      updater_id: updater_id,
      post_id: post_id,
      x: x,
      y: y,
      width: width,
      height: height,
      is_active: is_active,
      body: body,
      version: version,
    )
  end

  def merge_version
    prev = versions.last
    prev.update(x: x, y: y, width: width, height: height, is_active: is_active, body: body)
  end

  def merge_version?(updater_id)
    prev = versions.last
    prev && prev.updater_id == updater_id && prev.updated_at > 1.hour.ago
  end

  # Revert to a previous version.
  #
  # @rbs version: NoteVersion -- The version to revert to.
  # @rbs attributes: Array[Symbol] -- The attributes the user is allowed to change. The others are left as they are.
  # @rbs return: bool -- False if the old version is no longer valid.
  def revert_to(version, attributes:)
    update({
      x: version.x,
      y: version.y,
      width: version.width,
      height: version.height,
      body: version.body,
      is_active: version.is_active,
    }.slice(*attributes))
  end

  def copy_to(new_post)
    new_note = dup
    new_note.post_id = new_post.id
    new_note.version = 0

    width_ratio = new_post.image_width.to_f / post.image_width
    height_ratio = new_post.image_height.to_f / post.image_height
    new_note.scale(width_ratio, height_ratio, new_post.image_width, new_post.image_height)

    new_note.save(context: [:create, :copy])
    new_note
  end

  # @rbs return: ActiveSupport::SafeBuffer -- The sanitized HTML, or the HTML as escaped text if it can't be parsed.
  def sanitized_body
    (NoteSanitizer.sanitize(body) || CGI.escapeHTML(body).gsub(/\r?\n/, "<br>")).html_safe # rubocop:disable Rails/OutputSafety
  end

  def self.available_includes
    [:post]
  end
end
