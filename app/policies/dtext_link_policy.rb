# frozen_string_literal: true

class DtextLinkPolicy < ApplicationPolicy
  # Links are only visible if the text they're in is visible. New model types are hidden until they're added here. Links
  # in dmails are hidden from everyone, even the owner, so that API keys that can't read dmails can't use them to do it.
  def visible(relation)
    hidden_comments = policy(Comment).can_see_deleted? ? Comment.none : Comment.deleted

    links = relation.where(model_type: %w[WikiPage WikiPageVersion Pool])
    # XXX the double negation is to prevent postgres from choosing a bad query
    # plan (it doesn't know that most forum posts aren't mod-only posts).
    links = links.or(relation.forum_post.where.not(model_id: ForumPost.not_visible(user)))
    links.or(relation.comment.where.not(model_id: hidden_comments))
  end

  def searchable_attributes
    %i[id created_at updated_at link_type link_target model linked_wiki linked_tag]
  end
end
