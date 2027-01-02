# frozen_string_literal: true

# Delete posts that were unapproved after three days.
module PostPruner
  module_function

  def prune!
    prune_pending!
    prune_flagged!
    prune_appealed!
  end

  def prune_pending!
    Post.pending.expired.each do |post|
      next unless post.is_pending?
      prune_post!(post, "Unapproved in three days")
    end
  end

  def prune_flagged!
    PostFlag.expired.each do |flag|
      next unless flag.post.is_flagged?
      prune_post!(flag.post, "Unapproved in three days after returning to moderation queue")
    end
  end

  def prune_appealed!
    PostAppeal.expired.each do |appeal|
      prune_post!(appeal.post, "Unapproved in three days after returning to moderation queue")
    end
  end

  # Delete the post, unless it left the modqueue after it was loaded.
  def prune_post!(post, reason)
    post.with_lock do
      next unless post.in_modqueue?

      post.delete!(reason, user: User.system)
      raise ActiveRecord::Rollback if post.errors.any? # The rollback in `delete!` is ignored inside another transaction.
    end
  end
end
