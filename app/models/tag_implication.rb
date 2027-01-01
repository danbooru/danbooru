# frozen_string_literal: true

class TagImplication < TagRelationship
  MINIMUM_TAG_COUNT = 10
  MINIMUM_TAG_PERCENTAGE = 0.0001
  MAXIMUM_TAG_PERCENTAGE = 0.9

  attribute :id, :id

  has_many :child_implications, class_name: "TagImplication", primary_key: :consequent_name, foreign_key: :antecedent_name
  has_many :parent_implications, class_name: "TagImplication", primary_key: :antecedent_name, foreign_key: :consequent_name

  # Not validated when a BUR is approved, to allow failed BURs to be reapproved.
  validates :antecedent_name, uniqueness: { scope: [:consequent_name, :status], conditions: -> { active }, on: %i[create update request] }
  validate :absence_of_circular_relation
  validate :absence_of_transitive_relation
  validate :antecedent_is_not_aliased
  validate :consequent_is_not_aliased
  validate :tag_categories_are_compatible, on: :request
  validate :meets_tag_size_requirements, on: :request
  validate :has_wiki_page, on: :request

  scope :empty, -> { joins(:antecedent_tag).merge(Tag.empty) }

  concerning :HierarchyMethods do
    class_methods do
      def ancestors_of(names)
        with_recursive(recursive: [
          where(antecedent_name: names),
          joins("INNER JOIN recursive ON recursive.consequent_name = tag_implications.antecedent_name"),
        ]).joins("INNER JOIN recursive ON recursive.id = tag_implications.id")
      end

      def descendants_of(names)
        with_recursive(recursive: [
          where(consequent_name: names),
          joins("INNER JOIN recursive ON recursive.antecedent_name = tag_implications.consequent_name"),
        ]).joins("INNER JOIN recursive ON recursive.id = tag_implications.id")
      end

      def tags_implied_by(names)
        Tag.where(name: active.ancestors_of(names).select(:consequent_name)).where.not(name: names)
      end
    end
  end

  concerning :SearchMethods do
    class_methods do
      def search(params, current_user)
        q = super
        parsed = parse_search_params!(params, implied_from: [:string, { split: false }], implied_to: [:string, { split: false }])

        if parsed[:implied_from]
          q = q.where(id: ancestors_of(parsed[:implied_from]).select(:id))
        end

        if parsed[:implied_to]
          q = q.where(id: descendants_of(parsed[:implied_to]).select(:id))
        end

        q
      end
    end
  end

  concerning :ValidationMethods do
    def absence_of_circular_relation
      return if rejected?

      # We don't want a -> b -> a chains
      implied_tags = TagImplication.tags_implied_by(consequent_name).map(&:name)
      if implied_tags.include?(antecedent_name)
        errors.add(:base, "Tag implication can not create a circular relation with another tag implication")
      end
    end

    # If we already have a -> b -> c, don't allow a -> c.
    def absence_of_transitive_relation
      return if rejected?

      # Find everything else the antecedent implies, not including the current implication.
      implications = TagImplication.active.where("NOT (tag_implications.antecedent_name = ? AND tag_implications.consequent_name = ?)", antecedent_name, consequent_name)
      implied_tags = implications.tags_implied_by(antecedent_name).map(&:name)

      if implied_tags.include?(consequent_name)
        errors.add(:base, "#{antecedent_name} already implies #{consequent_name} through another implication")
      end
    end

    def antecedent_is_not_aliased
      return if rejected?

      # We don't want to implicate a -> b if a is already aliased to c
      if TagAlias.active.exists?(["antecedent_name = ?", antecedent_name])
        errors.add(:base, "Antecedent tag must not be aliased to another tag")
      end
    end

    def consequent_is_not_aliased
      return if rejected?

      # We don't want to implicate a -> b if b is already aliased to c
      if TagAlias.active.exists?(["antecedent_name = ?", consequent_name])
        errors.add(:base, "Consequent tag must not be aliased to another tag")
      end
    end

    # Require tags to have the same category. Doesn't apply when either tag is empty,
    # because they could have been populated from a previous update script. An empty
    # parent tag takes the child's category, unless it has an artist entry.
    def tag_categories_are_compatible
      return if antecedent_tag.empty? || (consequent_tag.empty? && consequent_tag.artist.blank?)
      if antecedent_tag.category != consequent_tag.category
        errors.add(:base, "Can't imply a #{antecedent_tag.category_name.downcase} tag to a #{consequent_tag.category_name.downcase} tag")
      end
    end

    # Require tags to have at least 10 posts or be at least 0.01% the size of
    # the parent tag, and not make up more than 90% of the parent tag. Only
    # applies to general tags. Doesn't apply when either tag is empty to allow
    # implying new tags.
    def meets_tag_size_requirements
      return unless antecedent_tag.general?
      return if antecedent_tag.empty? || consequent_tag.empty?

      if antecedent_tag.post_count < MINIMUM_TAG_COUNT
        errors.add(:base, "[[#{antecedent_name}]] must have at least #{MINIMUM_TAG_COUNT} posts")
      elsif antecedent_tag.post_count < (MINIMUM_TAG_PERCENTAGE * consequent_tag.post_count)
        errors.add(:base, "[[#{antecedent_name}]] must have at least #{(MINIMUM_TAG_PERCENTAGE * consequent_tag.post_count).ceil.to_i} posts")
      end

      # Counting the posts with either tag is slow for big tags. It's at least the consequent's count, so skip it if that's enough.
      return if antecedent_tag.post_count <= MAXIMUM_TAG_PERCENTAGE * consequent_tag.post_count

      max_count = MAXIMUM_TAG_PERCENTAGE * PostQuery.new("~#{antecedent_name} ~#{consequent_name}").fast_count(timeout: 0).to_i
      if antecedent_tag.post_count > max_count && max_count > 0
        errors.add(:base, "[[#{antecedent_name}]] can't make up more than #{(MAXIMUM_TAG_PERCENTAGE * 100).to_i}% of [[#{consequent_name}]]")
      end
    end

    def has_wiki_page
      if !antecedent_tag.empty? && antecedent_wiki.blank?
        errors.add(:base, "[[#{antecedent_name}]] must have a wiki page")
      end

      if !consequent_tag.empty? && consequent_wiki.blank?
        errors.add(:base, "[[#{consequent_name}]] must have a wiki page")
      end
    end
  end

  concerning :ApprovalMethods do
    def process!
      if consequent_tag.empty? && antecedent_tag.category != consequent_tag.category
        # new umbrella tags should inherit the category of the children
        consequent_tag.update!(category: antecedent_tag.category, updater: User.system, is_bulk_update_request: true)
      end
      update_posts!
    end

    def update_posts!
      CurrentUser.scoped(User.system) do
        Post.system_tag_match("#{antecedent_name} -#{consequent_name}").reorder(nil).parallel_find_each do |post|
          DanbooruLogger.info("post ##{post.id}: implying #{antecedent_name} -> #{consequent_name}")
          post.with_lock do
            post.save!
          end
        end
      end
    end
  end

  def self.available_includes
    super + [:child_implications, :parent_implications]
  end
end
