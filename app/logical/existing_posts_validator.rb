# frozen_string_literal: true

# A custom validator for ensuring that posts added to a list of post IDs exist. Posts that were already in the list aren't
# checked, so a list that contains a missing post can still be edited.
#
# @example
#   validates :post_ids, existing_posts: true
#
# @see https://guides.rubyonrails.org/active_record_validations.html#custom-validators
class ExistingPostsValidator < ActiveModel::EachValidator
  # @rbs record: ApplicationRecord -- The model being validated.
  # @rbs attribute: Symbol -- The name of the attribute being validated (e.g., :post_ids).
  # @rbs post_ids: Array[Integer]? -- The new list of post IDs.
  def validate_each(record, attribute, post_ids)
    # Don't look up posts when the list is too long or has invalid IDs.
    return if record.errors.include?(attribute)

    added_post_ids = post_ids.to_a - record.attribute_in_database(attribute).to_a
    missing_post_ids = added_post_ids - Post.where(id: added_post_ids).pluck(:id)
    return if missing_post_ids.empty?

    # Don't list every missing post, so a huge list doesn't make a huge error message.
    listed = missing_post_ids.first(10)
    listed << "#{missing_post_ids.size - 10} more" if missing_post_ids.size > 10
    record.errors.add(:base, "Can't add posts that don't exist: #{listed.to_sentence}")
  end
end
