# frozen_string_literal: true

class PostAppeal < ApplicationRecord
  MAX_LENGTH = 140

  dtext_attribute :reason, inline: true # defines :dtext_reason

  attribute :id, :id
  attribute :post_id, :id

  belongs_to :creator, class_name: "User"
  belongs_to :post

  before_validation { post&.lock! }
  validates :reason, visible_string: { allow_empty: true }, length: { maximum: MAX_LENGTH }
  validate :validate_post_is_appealable, on: :create, if: :post
  validate :validate_creator_is_not_limited, on: :create
  validates :creator, uniqueness: { scope: :post, message: "have already appealed this post" }, on: :create
  after_create :prune_disapprovals
  after_create :update_post

  enum :status, {
    pending: 0,
    succeeded: 1,
    rejected: 2,
  }, default: :pending

  scope :expired, -> { pending.where(post_appeals: { created_at: ...Danbooru.config.moderation_period.ago }) }

  def prune_disapprovals
    PostDisapproval.where(post: post).delete_all
  end

  def update_post
    post.update_columns(status: :appealed) # rubocop:disable Rails/SkipsModelValidations
  end

  module SearchMethods
    def search(params, current_user)
      q = search_attributes(params, current_user: current_user)

      q.apply_default_order(params)
    end
  end

  extend SearchMethods

  def validate_creator_is_not_limited
    errors.add(:creator, "have reached your appeal limit") if creator.upload_limit.appeal_limited?
  end

  def validate_post_is_appealable
    errors.add(:post, "cannot be appealed") if !post.is_appealable? || !post.visible?(creator)
  end

  def self.available_includes
    [:creator, :post]
  end
end
