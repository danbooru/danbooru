# frozen_string_literal: true

# Validates and applies the parent-child changes made by a post edit: changes to the post's parent (with `parent_id`,
# `parent:`, or `-parent:`), and changes to its children (with `child:` and `-child:`).
#
# The changes are checked against the final parent-child tree before the post is saved. Invalid changes are errors
# that fail the save, unless `Post#warn_on_invalid_relationships` is set. Then they're warnings instead, the invalid
# parent or child changes are skipped, and the rest of the edit is saved. This is used for edits from the HTML form,
# so users don't lose the rest of their edit because of a bad `parent:` or `child:` metatag.
#
# Child posts are updated after the post is saved, either all at once or not at all.
class PostRelationshipEdit
  # @param post [Post] The post being edited, before it's saved.
  # @param user [User, nil] The user editing the post, or nil for internal edits that skip permission checks.
  def initialize(post, user)
    @post = post
    @user = user
    @added_children = []
    @removed_children = []
  end

  # Checks the changes before the post is saved. Adds errors (or warnings) to the post for invalid changes.
  def validate
    return unless post.parent_id_changed? || parent_terms.present? || child_terms.present?

    child_errors = resolve_children
    lock_posts

    parent_errors = invalid_parent_terms.map { |term| "Could not update parent (#{term} is not a valid post ID)" }
    parent_errors = parent_change_errors if parent_errors.empty? && post.parent_id_changed?
    report(parent_errors) { revert_parent_change }

    if child_errors.empty? && added_children.present?
      if swapping_with_parent?
        @swapped_parent_id = post.parent_id
        post.parent_id = nil
      end

      child_errors = child_change_errors
    end

    report(child_errors) do
      post.parent_id = @swapped_parent_id if @swapped_parent_id.present?
      @swapped_parent_id = nil
      @added_children = []
      @removed_children = []
    end
  end

  # Updates the child posts after the post is saved. Must be called inside the post's transaction.
  def apply
    return if added_children.empty? && removed_children.empty?

    Post.transaction(requires_new: true) do
      removed_children.each { |child| child.update!(parent_id: nil) }
      # Move deeper children first, so a child's subtree doesn't count children that are about to be moved out of it.
      children = (added_children.size > 1) ? added_children.sort_by { |child| -child.ancestors.size } : added_children
      children.each { |child| child.update!(parent_id: post.id) }
    end

    post.association(:children).reset
    post.update_has_children_flag
  rescue ActiveRecord::RecordInvalid => e
    message = "Could not update child post ##{e.record.id} (#{e.record.errors.full_messages.join("; ")})"

    # A swap with the parent already saved the post without its parent, so the edit can't be kept without the swap.
    if post.warn_on_invalid_relationships && @swapped_parent_id.nil?
      post.warnings.add(:base, message)
    else
      post.errors.add(:base, message)
      raise ActiveRecord::RecordInvalid, post
    end
  end

  private

  attr_reader :post, :user, :added_children, :removed_children

  # Adds the errors to the post, or adds them as warnings and calls the block to skip the invalid changes.
  def report(errors)
    return if errors.empty?

    if post.warn_on_invalid_relationships
      errors.each { |error| post.warnings.add(:base, error) }
      yield if block_given?
    else
      errors.each { |error| post.errors.add(:base, error) }
    end
  end

  # @return [Array<String>] The error for the post's new parent, if it's invalid.
  def parent_change_errors
    return ["A post cannot be its own parent"] if post.persisted? && post.parent_id == post.id

    error = parent_change_error
    error.present? ? ["Could not set post ##{post.parent_id} as parent (#{error})"] : []
  end

  def parent_change_error
    parent = post.parent
    return nil if parent.nil? && post.parent_id.nil?
    return "post does not exist" if parent.nil?

    # Setting a child as the parent swaps them, which also changes the child.
    return "you don't have permission to edit it" if parent.parent_id_changed? && !editable?(parent)
    return "would create a parent-child loop" if post.in?(post.ancestors)
    return "parent-child chain cannot be more than #{Post::MAX_PARENT_DEPTH} levels deep" if parent_hierarchy_depth > Post::MAX_PARENT_DEPTH
    return "it already has the maximum of #{Post::MAX_CHILD_POSTS} child posts" if Post.where(parent_id: parent.id).count >= Post::MAX_CHILD_POSTS

    nil
  end

  # @return [Array<String>] The errors for the children being added.
  def child_change_errors
    ancestors = post.ancestors

    errors = added_children.filter_map do |child|
      error = if child == post.parent
        "cannot be both the parent and a child of this post"
      elsif child.in?(ancestors)
        "already an ancestor of this post"
      elsif ancestors.size + 2 + max_child_height([child.id], excluded_ids: [post.id, *added_children.map(&:id)]) > Post::MAX_PARENT_DEPTH
        "parent-child chain cannot be more than #{Post::MAX_PARENT_DEPTH} levels deep"
      end

      "Could not set post ##{child.id} as child (#{error})" if error.present?
    end

    current_child_ids = post.new_record? ? [] : Post.where(parent_id: post.id).where.not(id: post.parent_id).pluck(:id)
    child_count = (current_child_ids - removed_children.map(&:id) + added_children.map(&:id)).uniq.size
    if child_count > Post::MAX_CHILD_POSTS
      errors << "Could not update child posts (a post cannot have more than #{Post::MAX_CHILD_POSTS} child posts)"
    end

    errors
  end

  # Resolves the `child:` and `-child:` metatags, in order, into the list of children to add and remove. Posts the
  # user can't edit are skipped.
  #
  # @return [Array<String>] The errors for invalid metatags.
  def resolve_children
    return [] if child_terms.empty?

    if child_terms.size > Post::MAX_CHILD_POSTS
      return ["Could not update child posts (can't use more than #{Post::MAX_CHILD_POSTS} child: metatags at once)"]
    end

    current = post.new_record? ? {} : Post.where(parent_id: post.id).order(:id).select { |child| editable?(child) }.index_by(&:id)
    added = {}
    removed = {}
    errors = []

    child_terms.each do |term|
      case [term.name, term.value]
      in "child", "none"
        added.clear
        removed.merge!(current)

      in "-child", ids if valid_ids?(ids)
        Post.where(id: current.keys + added.keys).where_numeric_matches(:id, ids).pluck(:id).each do |id|
          added.delete(id)
          removed[id] = current[id] if current.key?(id)
        end

      # Only allow post IDs, like `1` or `1,2,3`, not `any`, `>1`, or `1..5`, which match arbitrary posts.
      in "child", /\A\d+(,\d+)*\z/ => ids if ids.count(",") >= Post::MAX_CHILD_POSTS
        errors << "Could not update child posts (can't add more than #{Post::MAX_CHILD_POSTS} child posts at once)"

      in "child", /\A\d+(,\d+)*\z/ => ids
        Post.where_numeric_matches(:id, ids).order(:id).limit(Post::MAX_CHILD_POSTS + 1).each do |child|
          if child.id == post.id
            errors << "A post cannot be its own child"
          elsif editable?(child)
            removed.delete(child.id)
            added[child.id] = child unless current.key?(child.id)
          end
        end

      else
        errors << "Could not update child posts (#{term} is not a valid list of post IDs)"
      end
    end

    @added_children = added.values
    @removed_children = removed.values
    errors.uniq
  end

  # Locks every post this edit changes and the post's parent chain, in a consistent order so concurrent edits can't
  # deadlock, then reloads the children and the parent so the checks and updates use their current state.
  def lock_posts
    ids = [post.id, *post.ancestors.map(&:id), post.parent_id_was, *added_children.map(&:id), *added_children.map(&:parent_id), *removed_children.map(&:id)]
    locked = Post.where(id: ids.compact.uniq).order(:id).lock.index_by(&:id)

    @added_children = added_children.filter_map { |child| locked[child.id] }.reject { |child| post.persisted? && child.parent_id == post.id }
    @removed_children = removed_children.filter_map { |child| locked[child.id] }.select { |child| child.parent_id == post.id }
    post.parent.reload unless post.parent.nil? || post.parent.parent_id_changed? # a child being swapped with the post has a pending change
  end

  # `child:<parent>` swaps the post with its parent, unless the edit also sets the parent.
  def swapping_with_parent?
    post.parent_id.present? && !post.parent_id_changed? && parent_terms.empty? && added_children.any? { |child| child.id == post.parent_id }
  end

  def revert_parent_change
    post.parent.restore_parent_id! if post.parent&.parent_id_changed?
    post.restore_parent_id!
    post.association(:parent).reset
  end

  # @return [Integer] The number of levels in the post's tree after the parent change, counting through this post.
  def parent_hierarchy_depth
    ancestors = post.ancestors
    height = post.persisted? ? max_child_height([post.id], excluded_ids: [*ancestors.map(&:id), post.id]) : 0
    ancestors.size + height + 1
  end

  # @return [Integer] The number of levels of descendants under the given posts, up to MAX_PARENT_DEPTH.
  def max_child_height(post_ids, excluded_ids: [])
    current_ids = post_ids.compact
    visited_ids = excluded_ids.compact
    height = 0

    while height < Post::MAX_PARENT_DEPTH && current_ids.present?
      visited_ids += current_ids
      current_ids = Post.where(parent_id: current_ids).where.not(id: visited_ids).pluck(:id)
      height += 1 if current_ids.present?
    end

    height
  end

  # @param value [String] The metatag value, like `1`, `1,2,3`, `1..5`, or `>5`.
  def valid_ids?(value)
    RangeParser.parse(value)
    true
  rescue RangeParser::ParseError
    false
  end

  def editable?(record)
    user.nil? || Pundit.policy!(user, record).update?
  end

  def parent_terms
    post.post_edit.pre_metatag_terms.select { |term| term.name.in?(%w[parent -parent]) && term.value.present? }
  end

  # `parent:none`, `parent:0`, `parent:123`, and `-parent:123` are valid; anything else is ignored.
  def invalid_parent_terms
    parent_terms.reject { |term| term.value.match?(/\A\d+\z/) || (term.name == "parent" && term.value == "none") }
  end

  def child_terms
    post.post_edit.child_metatag_terms.select { |term| term.value.present? }
  end
end
