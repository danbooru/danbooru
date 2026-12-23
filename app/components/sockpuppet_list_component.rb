# frozen_string_literal: true

# A list of other accounts that share a login session or network with a user. Only shown to moderators.
class SockpuppetListComponent < ApplicationComponent
  extend Memoist

  attr_reader :user, :current_user

  # @rbs user: User? -- The user to find other accounts for. Nothing is shown if it's nil.
  # @rbs current_user: User -- The current user. Accounts they can't see the events of aren't shown.
  # @rbs return: void
  def initialize(user:, current_user:)
    super
    @user = user
    @current_user = current_user
  end

  def render? #: bool
    user.present? && current_user.is_moderator? && user.level < User::Levels::MODERATOR && (session_ids.present? || ip_addresses.present?)
  end

  memoize def accounts #: Hash[Symbol, Hash[untyped, untyped]]
    user.sockpuppet_accounts(current_user)
  end

  def session_ids #: Hash[String, Array[User]]
    accounts[:session_ids]
  end

  def ip_addresses #: Hash[Danbooru::IpAddress, Array[User]]
    accounts[:ip_addresses]
  end

  # @rbs users: Array[User] -- The users to link to.
  # @rbs return: ActiveSupport::SafeBuffer -- A comma-separated list of links, with banned users highlighted.
  def user_links(users)
    links = users.sort_by(&:id).map do |user|
      link_to_user(user, classes: class_names("user-banned-color": user.is_banned?))
    end

    safe_join(links, ", ")
  end
end
