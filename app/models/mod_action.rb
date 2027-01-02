# frozen_string_literal: true

class ModAction < ApplicationRecord
  MOD_ONLY_CATEGORIES = %i[
    ip_ban_create
    ip_ban_delete
    ip_ban_undelete
    moderation_report_handled
    moderation_report_rejected
    email_address_update
    backup_code_send
    user_password_change
    user_password_reset
    user_2fa_disable
    user_logout
  ]

  SUPERADMIN_ONLY_CATEGORIES = %i[
    dmca_request_handled
    dmca_request_rejected
  ]

  attribute :id, :id

  dtext_attribute :description, inline: true # defines :dtext_description

  belongs_to :creator, class_name: "User"
  belongs_to :subject, polymorphic: true, optional: true

  # ####DIVISIONS#####
  # Groups:     0-999
  # Individual: 1000-1999
  # ####Actions#####
  # Create:   0
  # Update:   1
  # Delete:   2
  # Undelete: 3
  # Ban:      4
  # Unban:    5
  # Misc:     6-19
  enum :category, {
    user_delete: 2,
    user_undelete: 3,
    user_ban: 4,
    user_unban: 5,
    user_name_change: 6,
    user_level_change: 7,
    user_approval_privilege: 8,
    user_upload_privilege: 9,
    user_ban_update: 10,
    user_password_change: 11,
    user_password_reset: 12,
    user_2fa_disable: 13,
    user_logout: 14,
    user_account_upgrade: 19, # XXX unused
    user_feedback_update: 21,
    user_feedback_delete: 22,
    post_delete: 42,
    post_undelete: 43,
    post_ban: 44,
    post_unban: 45,
    post_permanent_delete: 46,
    post_move_favorites: 47,
    post_regenerate: 48,
    post_regenerate_iqdb: 49,
    post_note_lock_create: 210,
    post_note_lock_delete: 212,
    post_rating_lock_create: 220,
    post_rating_lock_delete: 222,
    post_vote_delete: 232,
    post_vote_undelete: 233,
    pool_delete: 62,
    pool_undelete: 63,
    media_asset_delete: 72,
    media_asset_expunge: 76,
    artist_ban: 184,
    artist_unban: 185,
    comment_update: 81,
    comment_delete: 82,
    comment_vote_delete: 92,
    comment_vote_undelete: 93,
    forum_topic_delete: 202,
    forum_topic_undelete: 203,
    forum_topic_lock: 206,
    forum_post_update: 101,
    forum_post_delete: 102,
    moderation_report_handled: 306,
    moderation_report_rejected: 307,
    tag_alias_create: 120,
    tag_alias_update: 121, # XXX unused
    tag_alias_delete: 122, # XXX unused
    tag_implication_create: 140,
    tag_implication_update: 141, # XXX unused
    tag_implication_delete: 142, # XXX unused
    tag_deprecate: 240,
    tag_undeprecate: 242,
    ip_ban_create: 160,
    ip_ban_delete: 162,
    ip_ban_undelete: 163,
    news_update_create: 300,
    news_update_update: 301,
    news_update_delete: 302,
    news_update_undelete: 303,
    site_credential_create: 400,
    site_credential_delete: 402,
    site_credential_enable: 406,
    site_credential_disable: 407,
    email_address_update: 501,
    backup_code_send: 606,
    dmca_request_handled: 706,
    dmca_request_rejected: 707,
    mass_update: 1000, # XXX unused
  }

  normalizes :category, with: ->(category) { category.to_s.parameterize.underscore.presence }

  def self.model_types
    %w[Artist Comment CommentVote DmcaRequest ForumPost ForumTopic IpBan ModerationReport NewsUpdate Pool Post PostVote SiteCredential Tag TagAlias TagImplication User]
  end

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)

    case params[:order]
    when "created_at_asc"
      q = q.order(created_at: :asc, id: :asc)
    else
      q = q.apply_default_order(params)
    end

    q
  end

  def category_id
    self.class.categories[category]
  end

  def self.log(description, category, subject:, user:)
    create!(description: description, category: category, subject: subject, creator: user)
  end

  def self.available_includes
    [:creator]
  end
end
