# frozen_string_literal: true

class Favorite < ApplicationRecord
  attribute :id, :id
  attribute :post_id, :id

  belongs_to :post, counter_cache: :fav_count
  belongs_to :user, counter_cache: :favorite_count

  validates :user_id, uniqueness: { scope: :post_id, message: "have already favorited this post" }
  after_create :upvote_post_on_create
  after_destroy :unvote_post_on_destroy

  scope :public_favorites, -> { where.not(user: User.has_private_favorites) }

  def self.search(params, current_user)
    q = search_attributes(params, current_user: current_user)
    q.apply_default_order(params)
  end

  def self.available_includes
    [:post, :user]
  end

  def upvote_post_on_create
    if Pundit.policy!(user, PostVote.new(post: post)).create? && !PostVote.active.exists?(post: post, user: user, score: 1)
      PostVote.create!(post: post, user: user, score: 1)
    end
  end

  def unvote_post_on_destroy
    vote = PostVote.active.positive.find_by(post: post, user: user)
    vote&.locked_update(is_deleted: true, updater: user)
  end
end
