# frozen_string_literal: true

# Applies a tag edit to all posts matching a search query.
# The left-hand side is a post search and the right-hand side is a string that will be added to that post's tag string.
class BulkUpdateRequest::Command::MassUpdate < BulkUpdateRequest::Command
  ALLOWED_METATAGS = %w[parent -parent child -child rating source pool -pool newpool] + TagCategory.categories

  def self.regex
    /\A(?:mass update|update) (?<first_search>.+?) -> (?<second_search>.*)\z/i
  end

  def initialize(params)
    @first_search = params[:first_search]
    @second_search = params[:second_search]
  end

  def from_query
    PostQuery.new(@first_search)
  end

  def tag_edit
    @tag_edit ||= PostEdit.new(nil, "", "", @second_search)
  end

  def affected_tags
    from_query.tag_names + tag_edit.tag_terms.map(&:name) + tag_edit.tag_categorization_terms.map(&:value)
  end

  def searched_pools
    from_query.select_metatags(:pool).filter_map { |metatag| Pool.find_by_name(metatag.value) }
  end

  def edited_pools
    tag_edit.metatag_terms.select { |metatag| metatag.name.in?(%w[pool -pool newpool]) }.filter_map { |metatag| Pool.find_by_name(metatag.value) }
  end

  # Moderators can approve adding a single tag to a few posts, like `mass update id:1,2,3 -> tag`.
  def approval_level(tags: nil)
    return User::Levels::MODERATOR if searches_few_post_ids? && tag_edit.adds_single_tag? && !tag_edit.changes_large_tag_category?(tags:)

    User::Levels::ADMIN
  end

  def process!(approved_at: nil, **)
    # Use pool IDs instead of names, so that renaming a pool while the update runs doesn't change which pools it uses.
    query = PostQuery.normalize(@first_search).replace_pools
    consequent = tag_edit.normalized_tag_string

    # The edited pools are only checked here, not before each batch, because updating the posts changes them.
    self.class.validate_unmodified!(query.metatags + tag_edit.metatag_terms, approved_at) if approved_at.present?
    self.class.mass_update(query, consequent, approved_at: approved_at)
  end

  def to_dtext
    lhs = PostQuery.normalize(@first_search, apply_aliases: false)
    rhs = PostQuery.normalize(@second_search, apply_aliases: false)

    lhs_link = lhs.is_simple_tag? ? "[[#{@first_search}]]" : "{{#{@first_search}}}"

    # Link `char:tag` to the tag's wiki, but keep the prefix in the text so it's clear the category is being changed.
    if (category_term = tag_edit.single_categorization_term)
      rhs_link = "[[#{category_term.value}|#{@second_search}]]"
    elsif rhs.is_simple_tag?
      rhs_link = "[[#{@second_search}]]"
    else
      rhs_link = "{{#{@second_search}}}"
    end

    "mass update #{lhs_link} -> #{rhs_link}"
  end

  def validate(errors:, **)
    if from_query.is_null_search?
      errors.add(:base, "Can't mass update {{#{@first_search}}} -> {{#{@second_search}}} (the search {{#{@first_search}}} has a syntax error)")
    end

    disallowed_metatags.each do |metatag|
      errors.add(:base, "Can't #{to_dtext} ('#{metatag}:' metatag is not allowed)")
    end

    tag_edit.unclosed_metatags.each do |metatag|
      errors.add(:base, "Can't #{to_dtext} ('#{metatag}:' metatag has an unclosed quote)")
    end

    # Updates search as an anonymous user, who can't see anyone's downvotes or saved searches, so these match nothing.
    from_query.select_metatags(*PostQuery::ORDER_METATAGS, :limit, :random, :downvote, :search).map(&:name).uniq.each do |name|
      errors.add(:base, "Can't #{to_dtext} ('#{name}:' metatag is not allowed in the search)")
    end

    if (search_error = from_query.error)
      errors.add(:base, "Can't #{to_dtext} (#{search_error})")
    end

    # Pools are looked up by exact name, so wildcards (`pool:cute_*`) and special values (`pool:any`) are rejected.
    from_query.select_metatags(:pool).each do |metatag|
      if Pool.find_by_name(metatag.value).nil?
        errors.add(:base, "Can't #{to_dtext} ({{#{metatag}}} does not exist)")
      end
    end

    from_query.select_metatags(:favgroup).each do |metatag|
      if FavoriteGroup.visible(User.anonymous).find_by_name_or_id(metatag.value, User.anonymous).nil?
        errors.add(:base, "Can't #{to_dtext} ({{#{metatag}}} does not exist)")
      end
    end

    # Searches for a missing user, or private favorites or votes, match nothing, so excluding them wouldn't exclude anything.
    from_query.select_metatags(*PostQuery::USER_METATAGS).each do |metatag|
      next if metatag.value.downcase.in?(%w[any none]) && metatag.name != "fav"

      user = User.find_by_name(metatag.value)
      if user.nil?
        errors.add(:base, "Can't #{to_dtext} ({{#{metatag}}} does not exist)")
      elsif metatag.name.in?(%w[fav upvote]) && !user.policy(User.anonymous).can_see_favorites?
        errors.add(:base, "Can't #{to_dtext} ({{#{metatag}}} is private)")
      end
    end

    # Anonymous users can't see who flagged or disapproved a post either, so these match nothing when they name a user.
    from_query.select_metatags(:flagger, :disapproved).each do |metatag|
      next if metatag.value.downcase.in?((metatag.name == "flagger") ? %w[any none] : PostDisapproval::REASONS)

      errors.add(:base, "Can't #{to_dtext} ({{#{metatag}}} is private)")
    end

    # Post edits look up pools by wildcard, so `pool:cute_*` would add posts to whichever pool matched first.
    tag_edit.metatag_terms.each do |metatag|
      if metatag.name.in?(%w[pool -pool]) && Pool.find_by_name(metatag.value).nil?
        errors.add(:base, "Can't #{to_dtext} ({{#{metatag}}} does not exist)")
      elsif metatag.name == "newpool" && metatag.value.include?("*")
        errors.add(:base, "Can't #{to_dtext} (pool names can't contain asterisks)")
      end
    end

    if tag_edit.post_metatag_terms.size > Post::MAX_METATAGS
      errors.add(:base, "Can't #{to_dtext} (can't use more than #{Post::MAX_METATAGS} metatags like pool: or child: in one update)")
    end

    tag_edit.invalid_parent_metatags.each do |metatag|
      errors.add(:base, "Can't #{to_dtext} (#{metatag} is not a valid post ID)")
    end

    # Changing the pool while searching it would make the next batch fail with "was modified after approval".
    if searched_pools.intersect?(edited_pools)
      errors.add(:base, "Can't #{to_dtext} (can't change the pool being searched; use convert instead to move a pool to a tag)")
    end

    # The tag an abbreviation matches can change after the request is submitted, or while its posts are being updated.
    affected_tags.select { |name| name.starts_with?("/") }.each do |name|
      errors.add(:base, "Can't mass update {{#{@first_search}}} -> {{#{@second_search}}} (use the full tag name instead of the abbreviation {{#{name}}})")
    end

    if errors.empty?
      tag_edit.tag_categorization_terms.each do |term|
        self.class.simulate_category_change(term.value, term.category)
      end
    end
  end

  # Simulate a tag category change during BUR validation without callbacks, so nothing is written to the cache or
  # enqueued as jobs before the validation transaction rolls back. Uses a negative ID so `tags_id_seq` isn't advanced.
  def self.simulate_category_change(name, category)
    return if name.blank? || category.nil?

    tag = Tag.find_by_name(name)
    if tag.present?
      tag.update_column(:category, category) # rubocop:disable Rails/SkipsModelValidations
    elsif Tag.new(name: name).valid?(:name)
      Tag.insert({ id: next_simulated_id, name: name, category: category, created_at: Time.zone.now, updated_at: Time.zone.now }) # rubocop:disable Rails/SkipsModelValidations
    end
  end

  def self.mass_update(antecedent, consequent, user: User.system, approved_at: nil)
    query = antecedent.is_a?(PostQuery) ? antecedent : PostQuery.normalize(antecedent)

    CurrentUser.scoped(user) do
      # Each batch is limited to the IDs found before the check, so posts added to a pool mid-update aren't updated.
      query.posts.reorder(nil).in_batches(use_ranges: false).each_with_index do |batch, i|
        validate_unmodified!(query.metatags, approved_at) if approved_at.present?

        # Update the first post by itself, so any new tags are created before the other posts are updated in
        # parallel. Otherwise the parallel updates race to create the same tags, and all but one of them fail.
        if i == 0
          first_post = batch.first
          if !update_post(first_post, consequent)
            raise BulkUpdateRequest::Processor::Error, "post ##{first_post.id} couldn't be updated: #{first_post.errors.full_messages.join("; ")}"
          end
          batch = batch.where.not(id: first_post.id)
        end

        batch.parallel_find_each do |post|
          update_post(post, consequent)
        end
      end
    end
  end

  def self.update_post(post, consequent)
    post.with_lock do
      post.tag_string += " #{consequent}"
      post.save
    end
  end

  # Fail if a pool or favgroup in a search or tag edit was modified after approval, or if a pool, favgroup, or user can't
  # be found anymore.
  #
  # @rbs metatags: Array[PostQuery::AST | PostEdit::Metatag] -- The metatags in the search or tag edit.
  # @rbs approved_at: ActiveSupport::TimeWithZone -- When the request was approved.
  def self.validate_unmodified!(metatags, approved_at)
    # Jobs run with the query cache on, which would hide edits made since the last check.
    ApplicationRecord.uncached do
      metatags.each do |metatag|
        case metatag.name
        when "pool", "-pool", "newpool"
          record = Pool.find_by_name(metatag.value)
          # The pool may have been created after approval by an earlier line, or by this line if the request was rerun.
          next if metatag.name == "newpool" && (record.nil? || record.created_at > approved_at)
        when "favgroup"
          record = FavoriteGroup.visible(User.anonymous).find_by_name_or_id(metatag.value, User.anonymous)
        when *PostQuery::USER_METATAGS
          next if metatag.value.downcase.in?(%w[any none])

          user = User.find_by_name(metatag.value)
          raise BulkUpdateRequest::Processor::Error, "{{#{metatag}}} does not exist" if user.nil?
          raise BulkUpdateRequest::Processor::Error, "{{#{metatag}}} is private" if metatag.name.in?(%w[fav upvote]) && !user.policy(User.anonymous).can_see_favorites?
          next
        else
          next
        end

        raise BulkUpdateRequest::Processor::Error, "{{#{metatag}}} does not exist" if record.nil?
        raise BulkUpdateRequest::Processor::Error, "{{#{metatag}}} was modified after approval" if record.updated_at > approved_at
      end
    end
  end

  private

  # True if the search is a short list of post IDs, like `id:1,2,3`.
  def searches_few_post_ids?
    query = PostQuery.normalize(@first_search, apply_aliases: false)
    query.is_list_of_ids? && query.find_metatag(:id).split(",").uniq.size <= Tag::SMALL_TAG_THRESHOLD
  end

  def disallowed_metatags
    metatags = tag_edit.metatag_terms.map(&:name).reject { |name| name.in?(ALLOWED_METATAGS) }
    (metatags + tag_edit.invalid_metatags).uniq
  end
end
