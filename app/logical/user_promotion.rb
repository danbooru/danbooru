# frozen_string_literal: true

# Promotes the user to a higher level, or grants them approver or unlimited
# uploader privileges. Also validates that the promotion is allowed, gives the
# user a feedback, sends them a notification dmail, and creates a mod action for
# the promotion.
class UserPromotion
  attr_reader :user, :promoter, :new_level

  # Initialize a new promotion.
  #: (User user, User promoter, Integer new_level) -> void
  def initialize(user, promoter, new_level)
    @user = user
    @promoter = promoter
    @new_level = new_level.to_i # A missing level becomes 0 (Anonymous), which User's level validation rejects.
  end

  # @rbs validate: bool -- if false, skip permission checks. Only for use from the command line, or when the caller has
  #   already checked permissions.
  def promote!(validate: true)
    user.with_lock do
      user.level = new_level

      validate! if validate

      if user.level_changed?
        create_user_feedback
        create_dmail
        create_mod_actions
      end

      user.save!
    end
  end

  private

  def create_mod_actions
    if user.level > user.level_was
      ModAction.log(%{promoted "#{user.name}":#{Routes.user_path(user)} from #{user.level_string_was} to #{user.level_string}}, :user_level_change, subject: user, user: promoter)
    else
      ModAction.log(%{demoted "#{user.name}":#{Routes.user_path(user)} from #{user.level_string_was} to #{user.level_string}}, :user_level_change, subject: user, user: promoter)
    end
  end

  def validate!
    if !promoter.is_moderator?
      raise User::PrivilegeError, "You can't promote or demote other users"
    elsif user.is_system?
      raise User::PrivilegeError, "You can't promote or demote the system account"
    elsif promoter == user
      raise User::PrivilegeError, "You can't promote or demote yourself"
    elsif user.level >= promoter.level
      raise User::PrivilegeError, "You can't promote other users to your rank or above"
    elsif user.level_was >= promoter.level
      raise User::PrivilegeError, "You can't promote or demote other users at your rank or above"
    elsif !user.level_changed?
      raise User::PrivilegeError, "#{user.name} is already at the #{user.level_string} level"
    elsif !user.valid?
      raise User::PrivilegeError, user.errors.full_messages.join(", ")
    end
  end

  # Build the dmail and user feedback message.
  def build_message
    level_string = user.level.in?([User::Levels::APPROVER, User::Levels::ADMIN]) ? "an #{user.level_string}" : "a #{user.level_string}"
    if user.level > user.level_was
      "You have been promoted to #{level_string} level account from #{user.level_string_was}."
    elsif user.level < user.level_was
      "You have been demoted to #{level_string} level account from #{user.level_string_was}."
    end
  end

  def create_dmail
    Dmail.create_automated(to_id: user.id, title: "Your account has been updated", body: build_message)
  end

  def create_user_feedback
    UserFeedback.create(user: user, creator: promoter, category: "neutral", body: build_message, disable_dmail_notification: true)
  end
end
