# frozen_string_literal: true

# Just like an alias, but without permanent redirect.
#
# @see TagMover
class BulkUpdateRequest::Command::Rename < BulkUpdateRequest::Command::CreateAlias
  # Rename can only be used for tags containing up to this amount of posts
  MAXIMUM_RENAME_COUNT = 200

  def self.regex
    /\Arename (?<old_name>[^[:space:]]+) -> (?<new_name>[^[:space:]]+)\z/i
  end

  def process!(**)
    TagMover.new(@old_name, @new_name).move!
  end

  def to_dtext
    "rename [[#{@old_name}]] -> [[#{@new_name}]]"
  end

  def validate(context:, errors:, approver:)
    validate_approver(context:, errors:, approver:)

    new_tag ||= Tag.new(name: @new_name)

    if old_tag.nil?
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] ([[#{@old_name}]] doesn't exist)")
    elsif @old_name == @new_name
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] (can't rename a tag to itself)")
    elsif old_tag.post_count > MAXIMUM_RENAME_COUNT
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] ([[#{@old_name}]] has more than #{MAXIMUM_RENAME_COUNT} posts, use an alias instead)")
    elsif new_tag.invalid?(:name)
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] (#{new_tag.errors.full_messages.join("; ")})")
    elsif reversed_alias.present?
      # Aliases are allowed to be reversed this way, but renames aren't.
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] ([[#{@new_name}]] is aliased to [[#{@old_name}]], use an alias to reverse it instead)")
    elsif (implication = conflicting_implication)
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] ([[#{implication.antecedent_name}]] implies [[#{implication.consequent_name}]], remove the implication first)")
    end
  end

  # Renaming a tag moves its implications to the new tag, which would make the new tag imply itself.
  def conflicting_implication #: TagImplication?
    TagImplication.active.find_by(antecedent_name: affected_tags, consequent_name: affected_tags)
  end

  def reversed_alias
    TagAlias.active.find_by(antecedent_name: @new_name, consequent_name: @old_name)
  end
end
