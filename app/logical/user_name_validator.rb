# frozen_string_literal: true

# Define a custom validator for user names.
#
# @example
#   validates :name, user_name: true
#
# @see https://guides.rubyonrails.org/active_record_validations.html#custom-validators
class UserNameValidator < ActiveModel::EachValidator
  MIN_LENGTH = 1
  MAX_LENGTH = 24
  ALLOWED_PUNCTUATION = "_.-" # All other punctuation characters are forbidden

  RESERVED_NAMES = [
    "any", "none", # conflicts with `approver:any` search syntax
    "new", "deactivate", "custom_style", # conflicts with user routes (/users/new, /users/deactivate, /users/custom_style)
    "mod", "administrator", # mod impersonation
    "owner",
    *User::Roles.map(&:to_s), # superadmin, admin, moderator, anonymous, banned, etc
  ]

  def validate_each(rec, attr, name)
    name = name.to_s
    current_user = rec.is_a?(UserNameChangeRequest) ? rec.user : rec

    if !options[:skip_uniqueness] && User.without(current_user).find_by_name(name).present?
      rec.errors.add(attr, "already taken")
    elsif !options[:skip_uniqueness] && !renamed_by_moderator?(rec) && recently_used_by_another_user?(name, current_user)
      rec.errors.add(attr, "was recently used by another user")
    elsif name.length <= MIN_LENGTH
      rec.errors.add(attr, "must be more than #{MIN_LENGTH} character long")
    elsif name.length > MAX_LENGTH
      rec.errors.add(attr, "must be less than #{MAX_LENGTH + 1} characters long")
    # \p{di} = default ignorable codepoints. Filters out Hangul filler characters (U+115F, U+1160, U+3164, U+FFA0)
    elsif name =~ /[[:space:]\p{di}]/
      rec.errors.add(attr, "can't contain whitespace")
    elsif name =~ /\A[[:punct:]]/
      rec.errors.add(attr, "can't start with '#{name.first}'")
    elsif name =~ /[[:punct:]]\z/
      rec.errors.add(attr, "can't end with '#{name.last}'")
    elsif name =~ /\.(#{Mime::EXTENSION_LOOKUP.keys.join("|")})\z/io
      rec.errors.add(attr, "can't end with a file extension")
    elsif name.include?("__")
      rec.errors.add(attr, "can't contain multiple underscores in a row")
    elsif forbidden_characters(name).present?
      rec.errors.add(attr, "can't contain #{forbidden_characters(name).map { |c| "'#{c}'" }.to_sentence}")
    elsif name !~ /\A([a-zA-Z0-9]|\p{Han}|\p{Hangul}|\p{Hiragana}|\p{Katakana}|[#{ALLOWED_PUNCTUATION}])+\z/o
      rec.errors.add(attr, "must contain only basic letters or numbers")
    # Kangxi radicals (⼭ => 山), halfwidth Katakana (ﾊﾝｶｸ => ハンカク), and other compatibility forms that look like normal
    # characters. Only checked for new names, so existing accounts with these names aren't forced to change them.
    elsif !rec.persisted? && name != name.unicode_normalize(:nfkc)
      rec.errors.add(attr, "must be written as '#{name.unicode_normalize(:nfkc)}'")
    elsif name =~ /\Auser_\d+\z/i
      rec.errors.add(attr, "can't be the same as a deleted user")
    elsif name.downcase.in?(RESERVED_NAMES) || (name.casecmp?(Danbooru.config.system_user) && !system_account?(current_user))
      rec.errors.add(attr, "is a reserved name and can't be used")
    elsif name =~ Regexp.union(Danbooru.config.user_name_blacklist)
      rec.errors.add(attr, "is not allowed")
    end
  end

  # @rbs return: Array[String] -- The punctuation characters in the name that aren't allowed.
  def forbidden_characters(name)
    name.delete(ALLOWED_PUNCTUATION).chars.grep(/[[:punct:]]/).uniq
  end

  # @rbs return: bool -- True if the user is the existing system account, so its own name isn't reported as invalid.
  def system_account?(user)
    user&.persisted? && user.is_system?
  end

  # @rbs return: bool -- True if a moderator is changing another user's name.
  def renamed_by_moderator?(rec)
    rec.is_a?(UserNameChangeRequest) && rec.updater.present? && rec.updater != rec.user
  end

  # @rbs return: bool -- True if another user changed their name away from this name in the last year.
  def recently_used_by_another_user?(name, user)
    UserNameChangeRequest
      .where.not(user: user)
      .where(created_at: 1.year.ago..)
      .where_iequals(:original_name, User.normalize_name(name))
      .exists?
  end
end
