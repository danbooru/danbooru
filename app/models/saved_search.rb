# frozen_string_literal: true

class SavedSearch < ApplicationRecord
  REDIS_EXPIRY = 1.hour
  QUERY_LIMIT = 1000
  MAX_TAGS = 150

  # Cached in place of the post IDs for searches with no results, because Redis can't store empty sets.
  NO_RESULTS = 0

  attribute :id, :id

  belongs_to :user

  normalizes :query, with: ->(query) { SavedSearch.normalize_query(query) }
  normalizes :labels, with: ->(labels) { SavedSearch.normalize_labels(labels) }

  # Lock the user, so the uniqueness check can't race with another save or a tag rename merging searches.
  before_validation(if: -> { user_id.present? && (new_record? || query_changed?) }) { User.lock.find_by(id: user_id) }

  validates :query, visible_string: true, if: -> { new_record? || query_changed? }
  validates :query, uniqueness: { scope: :user_id, message: "has already been saved" }, if: -> { new_record? || query_changed? }
  # Merging duplicate searches can go over the limit, so only enforce it when labels are added.
  validates :labels, length: { maximum: 20, too_long: "can't have more than 20 labels" }, if: -> { labels_changed? && labels.size > labels_was.to_a.size }
  validates :labels, array: { length: { maximum: 100, too_long: "can't have labels more than 100 characters long" }}, if: :labels_changed?
  validate :validate_query, if: :query_changed?
  validate :validate_count, on: :create

  scope :labeled, ->(label) { where_array_includes_any_lower(:labels, [normalize_label(label)]) }
  scope :has_tag, ->(name) { where_regex(:query, "(^| )[~-]?#{Regexp.escape(name)}( |$)", flags: "i") }

  concerning :Redis do
    extend Memoist

    class_methods do
      extend Memoist

      memoize def redis
        return nil if Danbooru.config.redis_url.blank?

        # After two connection errors within 5 seconds, fail immediately for the next 5 seconds instead of waiting for more timeouts.
        ::Redis.new(url: Danbooru.config.redis_url, circuit_breaker: { error_threshold: 2, error_timeout: 5 })
      end

      def post_ids_for(user_id, label: nil)
        return [] if redis.nil?

        queries = queries_for(user_id, label: label)
        post_ids = Set.new
        queries.each do |query|
          redis_key = "search:#{query}"
          if redis.exists?(redis_key)
            sub_ids = redis.smembers(redis_key).map(&:to_i) - [NO_RESULTS]
            post_ids.merge(sub_ids)
          else
            PopulateSavedSearchJob.perform_later(query)
          end
        end
        post_ids.to_a.sort.last(QUERY_LIMIT)
      rescue ::Redis::BaseError => e
        DanbooruLogger.log(e)
        []
      end
    end

    def refreshed_at
      return Time.zone.now if SavedSearch.redis.nil?

      ttl = SavedSearch.redis.ttl("search:#{normalized_query}")
      return nil if ttl < 0
      (REDIS_EXPIRY.to_i - ttl).seconds.ago
    rescue ::Redis::BaseError => e
      DanbooruLogger.log(e)
      nil
    end
    memoize :refreshed_at

    def cached_size
      return 0 if SavedSearch.redis.nil?

      redis_key = "search:#{normalized_query}"
      return 0 if SavedSearch.redis.sismember(redis_key, NO_RESULTS)

      SavedSearch.redis.scard(redis_key)
    rescue ::Redis::BaseError => e
      DanbooruLogger.log(e)
      0
    end
    memoize :cached_size
  end

  concerning :Labels do
    class_methods do
      def normalize_labels(labels)
        # XXX should sort and uniq, but will break some use cases.
        labels.map { |label| normalize_label(label) }.compact_blank
      end

      def normalize_label(label)
        label.to_s.unicode_normalize(:nfc).normalize_whitespace.downcase.gsub(/[[:space:]]+/, "_").squeeze("_").gsub(/\A_|_\z/, "")
      end

      def all_labels
        select(Arel.sql("distinct unnest(labels) as label")).order(:label)
      end

      def labels_like(label)
        all_labels.select { |ss| ss.label.ilike?(label) }.map(&:label)
      end

      def labels_for(user_id)
        SavedSearch
          .where(user_id: user_id)
          .order(label: :asc)
          .pluck(Arel.sql("distinct unnest(labels) as label"))
      end
    end

    def label_string
      labels.join(" ")
    end

    def label_string=(val)
      self.labels = val.to_s.split(/[[:space:]]+/)
    end
  end

  concerning :Search do
    class_methods do
      def search(params, current_user)
        q = search_attributes(params, current_user: current_user)
        parsed = parse_search_params!(params, label: :string)

        if parsed[:label]
          q = q.labeled(parsed[:label])
        end

        case params[:order]
        when "query"
          q = q.order(:query).order(id: :desc)
        when "label"
          q = q.order(:labels).order(id: :desc)
        else
          q = q.apply_default_order(params)
        end

        q
      end

      def populate(query, timeout: 10_000)
        return if redis.nil?

        redis_key = "search:#{query}"
        return if redis.exists?(redis_key)

        post_ids = Post.with_timeout(timeout, []) do
          Post.anon_tag_match(query).limit(QUERY_LIMIT).pluck(:id)
        rescue PostQuery::Error, Searchable::SearchError
          [] #: Array[Integer]
        end

        redis.multi do |transaction|
          transaction.sadd(redis_key, post_ids.presence || [NO_RESULTS])
          transaction.expire(redis_key, REDIS_EXPIRY.to_i)
        end
      end
    end
  end

  concerning :Queries do
    extend Memoist

    class_methods do
      def normalize_query(query)
        PostQuery.new(query.to_s).replace_aliases.to_infix
      end

      def queries_for(user_id, label: nil)
        searches = SavedSearch.where(user_id: user_id)
        searches = searches.labeled(label) if label.present?
        queries = searches.map(&:normalized_query)
        queries.sort.uniq
      end

      # If the rewritten query is one the user has already saved, the labels are added to that search and this one is deleted.
      def rewrite_queries!(old_name, new_name)
        has_tag(old_name).find_each do |saved_search|
          # Lock the user so they can't save the rewritten query between the duplicate check and the save.
          transaction do
            User.lock.find(saved_search.user_id)
            saved_search = SavedSearch.lock.find_by(id: saved_search.id)
            next if saved_search.nil?

            saved_search.rewrite_query(old_name, new_name)

            # Compare the raw query, not a normalized one, because that's what the unique index is on.
            duplicate = SavedSearch.where(user_id: saved_search.user_id).where.not(id: saved_search.id).lock.find_by("saved_searches.query = ?", saved_search.query)

            if duplicate.present?
              duplicate.labels |= saved_search.labels
              duplicate.save!(validate: false)
              saved_search.destroy!
            else
              saved_search.save!(validate: false)
            end
          end
        end
      end
    end

    def query=(query)
      super
      flush_cache(:post_query)
      flush_cache(:normalized_query)
    end

    memoize def post_query
      PostQuery.new(query)
    end

    memoize def normalized_query
      PostQuery.normalize(query).sort.to_s
    end

    def rewrite_query(old_name, new_name)
      query.gsub!(/(?:\A| )([-~])?#{Regexp.escape(old_name)}(?: |\z)/i) { " #{$1}#{new_name} " }
      query.strip!
    end
  end

  def validate_query
    # Postgres can't fit values over about 2700 bytes into a btree index.
    if query.to_s.bytesize > 2500
      errors.add(:query, "can't be more than 2500 bytes long")
    elsif post_query.total_term_count > MAX_TAGS
      errors.add(:query, "can't have more than #{MAX_TAGS} tags")
    elsif user.present? && post_query.term_count > user.tag_query_limit
      errors.add(:query, "can't have more than #{user.tag_query_limit} tags")
    elsif (error = post_query.error)
      errors.add(:query, error)
    end
  end

  def validate_count
    if user.saved_searches.count >= user.max_saved_searches
      errors.add(:user, "can only have up to #{user.max_saved_searches} " + "saved search".pluralize(user.max_saved_searches))
    end
  end
end
