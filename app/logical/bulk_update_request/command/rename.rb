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
    elsif (child, parent = conflicting_implication)
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] ([[#{child}]] implies [[#{parent}]], remove the implications between them first)")
    elsif (new_alias = TagAlias.active.find_by(antecedent_name: @new_name)) && old_implications.exists?
      errors.add(:base, "Can't rename [[#{@old_name}]] -> [[#{@new_name}]] ([[#{@new_name}]] is aliased to [[#{new_alias.consequent_name}]], so implications can't be moved to it)")
    end

    simulate_tag_move if errors.empty?
  end

  def reversed_alias
    TagAlias.active.find_by(antecedent_name: @new_name, consequent_name: @old_name)
  end
end
