# frozen_string_literal: true

# Merges tags and creates a permanent redirect from one tag to another.
#
# @see TagAlias
# @see TagMover
class BulkUpdateRequest::Command::CreateAlias < BulkUpdateRequest::Command
  def self.regex
    /\A(?:create alias|alias) (?<old_name>[^[:space:]]+) -> (?<new_name>[^[:space:]]+)\z/i
  end

  def initialize(params)
    @old_name = Tag.normalize_name(params[:old_name])
    @new_name = Tag.normalize_name(params[:new_name])
  end

  def affected_tags
    [@old_name, @new_name]
  end

  def process!(approver:, forum_topic:, **)
    TagAlias.approve!(antecedent_name: @old_name, consequent_name: @new_name, approver: approver, forum_topic: forum_topic)
  end

  def to_dtext
    "create alias [[#{@old_name}]] -> [[#{@new_name}]]"
  end

  def validate(context:, errors:, approver:)
    tag_alias = TagAlias.new(id: self.class.next_simulated_id, creator: User.system, antecedent_name: @old_name, consequent_name: @new_name)
    tag_alias.save(context: context)
    if tag_alias.errors.present?
      errors.add(:base, "Can't create alias [[#{tag_alias.antecedent_name}]] -> [[#{tag_alias.consequent_name}]] (#{tag_alias.errors.full_messages.join("; ")})")
    # Implications directly between the two tags were already removed by saving the alias.
    elsif (child, parent = conflicting_implication)
      errors.add(:base, "Can't create alias [[#{@old_name}]] -> [[#{@new_name}]] ([[#{child}]] implies [[#{parent}]], remove the implications between them first)")
    end

    validate_approver(context:, errors:, approver:)
    simulate_tag_move if errors.empty?
  end

  # Move the old tag's implications to the new tag, so later lines are validated with them moved. This is done in bulk
  # instead of with TagMover#move_implications!, because tags can have too many to move one by one during a request.
  def simulate_tag_move
    Tag.find_or_create_by_name(@new_name)
    implications = TagImplication.active

    # Skip implications that would be redundant because the new tag already has them.
    implications.where(antecedent_name: @old_name).where.not(consequent_name: implications.ancestors_of(@new_name).select(:consequent_name)).update_all(antecedent_name: @new_name) # rubocop:disable Rails/SkipsModelValidations
    implications.where(consequent_name: @old_name).where.not(antecedent_name: implications.descendants_of(@new_name).select(:antecedent_name)).update_all(consequent_name: @new_name) # rubocop:disable Rails/SkipsModelValidations
    old_implications.update_all(status: "deleted") # rubocop:disable Rails/SkipsModelValidations
  end

  # The active implications to or from the old tag.
  def old_implications #: ActiveRecord::Relation
    TagImplication.active.where(antecedent_name: @old_name).or(TagImplication.active.where(consequent_name: @old_name))
  end

  # Aliasing or renaming a tag moves its implications to the new tag, which would make the new tag imply itself. Returns
  # the names of the child and parent tag if either tag implies the other, directly or through other tags.
  def conflicting_implication #: Array[String]?
    affected_tags.permutation(2).find { |child, parent| TagImplication.tags_implied_by(child).exists?(name: parent) }
  end

  # Aliasing and renaming also move the old tag's implications and *_(cosplay) and *_(style) tags to the new tag. Only
  # admins can do this to big tags, or alias or rename banned artists. Checked here instead of in `approval_level` because
  # it needs extra queries.
  def validate_approver(context:, errors:, approver:)
    return unless context == :approval && !approver.is_admin?

    if (banned_artist = Artist.banned.find_by(name: affected_tags))
      errors.add(:base, "Can't approve #{to_dtext} ([[#{banned_artist.name}]] is a banned artist; requires Admin)")
      return
    end

    return unless old_tag.present? && new_tag.present? && !new_tag.empty? && !new_tag.is_small_tag?

    # A general old tag becomes an artist tag when it's aliased to an artist tag (see TagMover#move_tag_category!).
    old_is_artist = old_tag.artist? || (old_tag.general? && new_tag.artist?)
    cosplay_tag = Tag.find_by_name("#{old_tag.name}_(cosplay)")
    style_tag = Tag.find_by_name("#{old_tag.name}_(style)") if old_is_artist

    if old_tag.antecedent_implications.exists?
      errors.add(:base, "Can't approve #{to_dtext} ([[#{old_tag.name}]] has implications; requires Admin)")
    elsif cosplay_tag.present? && !cosplay_tag.is_small_tag?
      errors.add(:base, "Can't approve #{to_dtext} ([[#{cosplay_tag.name}]] is too large; requires Admin)")
    elsif style_tag.present? && !style_tag.is_small_tag?
      errors.add(:base, "Can't approve #{to_dtext} ([[#{style_tag.name}]] is too large; requires Admin)")
    end
  end

  def old_tag
    @old_tag ||= Tag.find_by_name(@old_name)
  end

  def new_tag
    @new_tag ||= Tag.find_by_name(@new_name)
  end

  def approval_level(tags: nil)
    old = tags.present? ? tags.find { |tag| tag.name == @old_name } : old_tag
    new = tags.present? ? tags.find { |tag| tag.name == @new_name } : new_tag

    old_is_small_artist = old.present? && old.artist? && old.is_small_tag?
    new_is_small_artist = new.blank? || new.empty? || (new.artist? && new.is_small_tag?)
    return User::Levels::BUILDER if old_is_small_artist && new_is_small_artist

    old_is_small = old.blank? || old.empty? || old.is_small_tag?
    new_is_small = new.blank? || new.empty? || new.is_small_tag?
    return User::Levels::MODERATOR if old_is_small && new_is_small

    # Aliasing also changes the new tag's category if it's general and the old tag isn't. Only allow this for small new tags.
    changes_new_category = old.present? && new.present? && !old.general? && new.general?
    return User::Levels::MODERATOR if old_is_small && !changes_new_category

    User::Levels::ADMIN
  end
end
