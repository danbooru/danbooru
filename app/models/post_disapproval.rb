# frozen_string_literal: true

class PostDisapproval < ApplicationRecord
  DELETION_THRESHOLD = 1.month
  REASONS = %w[disinterest poor_quality breaks_rules]

  dtext_attribute :message, inline: true # defines :dtext_message

  attribute :id, :id
  attribute :post_id, :id

  belongs_to :post
  belongs_to :user

  normalizes :message, with: ->(value) { value.presence }
  validates :user, uniqueness: { scope: :post, message: "have already hidden this post" }
  validates :reason, inclusion: { in: REASONS }
  validates :message, visible_string: { allow_empty: true }, length: { maximum: 140 }
  validate :validate_disapproval

  scope :with_message, -> { where.not(message: nil) }
  scope :without_message, -> { where(message: nil) }
  scope :breaks_rules, -> { where(reason: "breaks_rules") }
  scope :poor_quality, -> { where(reason: "poor_quality") }
  scope :disinterest, -> { where(reason: "disinterest") }

  def self.prune!
    PostDisapproval.where("post_id in (select _.post_id from post_disapprovals _ where _.created_at < ?)", DELETION_THRESHOLD.ago).delete_all
  end

  concerning :SearchMethods do
    class_methods do
      def search(params, current_user)
        q = search_attributes(params, current_user: current_user)

        has_message = parse_search_params!(params, has_message: :boolean)[:has_message]

        q = q.with_message if has_message == true
        q = q.without_message if has_message == false

        case params[:order]
        when "post_id", "post_id_desc"
          q = q.order(post_id: :desc, id: :desc)
        else
          q = q.apply_default_order(params)
        end

        q
      end
    end
  end

  def self.available_includes
    [:user, :post]
  end

  def validate_disapproval
    if post&.is_active?
      errors.add(:post, "is already active and cannot be disapproved")
    end
  end
end
