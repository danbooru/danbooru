# frozen_string_literal: true

# Changes a tag's category.
# Creates the tag if it doesn't exist. The tag must not have an artist entry if switching away from the artist category.
class BulkUpdateRequest::Command::Category < BulkUpdateRequest::Command
  def self.regex
    /\Acategory (?<tag_name>[^[:space:]]+) -> (?<category_name>.*)\z/i
  end

  def initialize(params)
    @tag_name = Tag.normalize_name(params[:tag_name])
    @category_name = params[:category_name].downcase
  end

  def affected_tags
    [@tag_name]
  end

  def process!(**)
    Tag.find_or_create_by_name(@tag_name).update!(category: category, updater: User.system, is_bulk_update_request: true)
  end

  def to_dtext
    "category [[#{@tag_name}]] -> #{@category_name}"
  end

  def validate(context:, errors:, **)
    if category.nil?
      errors.add(:base, "Can't change the category of [[#{@tag_name}]] to #{@category_name} (#{@category_name} is not a valid category)")
    elsif context == :request && category == tag&.category
      errors.add(:base, "Can't change the category of [[#{@tag_name}]] to #{@category_name} ([[#{@tag_name}]] is already in that category)")
    elsif context == :request && Artist.exists?(name: @tag_name) && category != Tag.categories.artist
      errors.add(:base, "Can't change the category of [[#{@tag_name}]] to #{@category_name} ([[#{@tag_name}]] has an artist entry)")
    else
      tag = Tag.find_or_create_by_name(@tag_name)

      if tag.errors.present?
        errors.add(:base, "Can't change the category of [[#{@tag_name}]] to #{@category_name} (#{tag.errors.full_messages.join("; ")})")
      else
        # Simulate the category change while skipping validations.
        # @see https://github.com/danbooru/danbooru/commit/f672e11160c21c6acb4676e61e09666f9525b7d2#r198302427
        tag.update_column(:category, category) # rubocop:disable Rails/SkipsModelValidations
      end
    end
  end

  def approval_level(tags: nil)
    tag = tags.present? ? tags.find { |tag| tag.name == @tag_name } : self.tag

    return User::Levels::MODERATOR if tag.blank? || tag.is_small_tag?
    User::Levels::ADMIN
  end

  def tag
    @tag ||= Tag.find_by_name(@tag_name)
  end

  def category
    Tag.categories.value_for(@category_name)
  end
end
