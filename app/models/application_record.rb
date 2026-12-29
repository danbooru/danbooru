# frozen_string_literal: true

class ApplicationRecord < ActiveRecord::Base
  self.abstract_class = true

  include Deletable
  include Mentionable
  include DTextAttribute
  include ArrayAttribute
  include HasDtextLinks
  extend HasBitFlags
  extend Searchable
  extend Aggregatable

  concerning :PaginationMethods do
    class_methods do
      def paginate(*args, **options)
        extending(PaginationExtension).paginate(*args, **options)
      end

      # Perform a search using the model's `search` method, then paginate the results.
      #
      # @rbs params: Hash[untyped, untyped] -- The URL request params from the user
      # @rbs page: Integer -- The page number
      # @rbs limit: Integer -- The number of posts per page
      # @rbs max_limit: Integer -- The maximum number of posts per page
      # @rbs count_pages: bool -- If true, calculate the number of pages of results, unless
      #   there are too many to count. If false (the default), don't calculate the number of
      #   pages of results; assume there are too many pages to count.
      # @rbs cap_count: Integer? -- The most results to count (see `PaginationExtension#paginate`).
      # @rbs count: Integer? -- the precalculated number of search results, or nil to calculate it
      # @rbs defaults: Hash[untyped, untyped] -- The default params for the search
      # @rbs current_user: User -- The user performing the search
      def paginated_search(params, page: params[:page], limit: params[:limit], max_limit: 1_000, count_pages: params[:search].present?, cap_count: nil, count: nil, defaults: {}, current_user: CurrentUser.user)
        search_params = params.fetch(:search, {}).permit!
        search_params = defaults.merge(search_params).with_indifferent_access

        search(search_params, current_user).paginate(page, limit: limit, max_limit: max_limit, count: count, search_count: count_pages, cap_count: cap_count)
      end
    end
  end

  concerning :PrivilegeMethods do
    class_methods do
      # @rbs return: ActiveRecord::Relation -- The records the user is allowed to see (see ApplicationPolicy#visible).
      def visible(user)
        policy(user).visible(all)
      end

      def visible_for_search(attribute, current_user)
        policy(current_user).visible_for_search(all, attribute)
      end

      # @raise [Pundit::NotDefinedError] If the model doesn't have a policy.
      # @rbs skip
      def policy(current_user)
        Pundit.policy!(current_user, self)
      end

      # Used by Pundit to find the policy. Memoized because looking up the policy by name for every record in an API response is slow.
      # @rbs return: singleton(ApplicationPolicy)? -- The model's policy, or nil if it doesn't have one.
      def policy_class
        @policy_class ||= "#{name}Policy".safe_constantize
      end
    end

    def policy(current_user)
      Pundit.policy(current_user, self)
    end
  end

  concerning :ApiMethods do
    included do
      # True if this record is included in an API response but the user isn't allowed to see it.
      attr_accessor :hidden_from_api
    end

    class_methods do
      # @rbs skip
      def available_includes
        []
      end

      # @rbs return: Array[Symbol] -- The model's column names. Memoized because it's used for every record in an API response.
      def column_symbols
        @column_symbols ||= column_names.map(&:to_sym).freeze
      end

      # Split a list of API attributes into columns and methods. Memoized because most records in an API response have the same list.
      #
      # @rbs api_attributes: Array[Symbol] -- The attributes returned by the policy's `api_attributes` method.
      # @rbs return: [Array[Symbol], Array[Symbol]] -- The names of the columns and the names of the methods.
      def split_api_attributes(api_attributes)
        @split_api_attributes ||= {} #: Hash[Array[Symbol], [Array[Symbol], Array[Symbol]]]
        @split_api_attributes[api_attributes] ||= api_attributes.partition { |attr| has_attribute?(attr) }
      end

      # Mark the records included in an API response that the user isn't allowed to see, so they're left out of the
      # response. Uses one `visible` query per model instead of checking each record separately.
      #
      # @rbs records: Array[ApplicationRecord] -- The records being returned.
      # @rbs includes: Array[Symbol | Hash[untyped, untyped]] -- The included associations, as returned by
      #   ParameterBuilder#includes_parameters.
      # @rbs user: User -- The current user.
      def hide_invisible_includes!(records, includes, user)
        included_records(records, includes).group_by(&:class).each do |model, children|
          next if model.visible(user).to_sql == model.all.to_sql # Skip models the user can see everything of.

          visible_ids = model.visible(user).where(id: children.map(&:id)).pluck(:id).to_set
          children.each { it.hidden_from_api = !it.id.in?(visible_ids) }
        end
      end

      # @rbs return: Array[ApplicationRecord] -- All the preloaded records in the given (possibly nested) includes.
      def included_records(records, includes)
        includes.flat_map do |include|
          name, nested = include.is_a?(Hash) ? include.first : [include, []]
          children = records.flat_map { Array.wrap(it.association(name).target) if it.class.reflect_on_association(name) }.compact
          children + included_records(children, nested)
        end
      end

      def multiple_includes
        reflections.select { |_, v| v.macro == :has_many }.keys.map(&:to_sym)
      end

      def associated_models(name)
        if reflections[name].options[:polymorphic]
          reflections[name].active_record.try(:model_types) || []
        else
          [reflections[name].class_name]
        end
      end
    end

    def available_includes
      self.class.available_includes
    end

    # XXX deprecated, shouldn't expose this as an instance method.
    def api_attributes(user: CurrentUser.user)
      policy_class = self.class.policy_class || ApplicationPolicy
      policy_class.new(user, self).api_attributes
    end

    # The associations hidden from the user in API responses because their foreign key is hidden (e.g. the creator of a deleted comment).
    def hidden_associations
      hidden_columns = self.class.column_symbols - api_attributes
      self.class.reflect_on_all_associations(:belongs_to).select { it.foreign_key.to_sym.in?(hidden_columns) }.map(&:name)
    end

    # XXX deprecated, shouldn't expose this as an instance method.
    def html_data_attributes(user: CurrentUser.user)
      policy = Pundit.policy(user, self) || ApplicationPolicy.new(user, self)
      policy.html_data_attributes
    end

    def serializable_hash(opts = {})
      options = opts.dup || {}

      if options[:only].is_a?(String)
        options = options.except(:methods, :include).merge(ParameterBuilder.new(options[:only], self).serial_parameters)
        methods = options[:methods].to_a
        attributes = options[:only] - methods
      else
        attributes, methods = self.class.split_api_attributes(api_attributes)
        methods += options[:methods] if options[:methods].present? && !options[:nested] # nested options are shared by sibling records with different visible methods

        if options[:only]
          attributes &= options[:only]
          methods &= options[:only]
        end
      end

      if options[:include].present?
        options[:include] = Array.wrap(options[:include]).map { it.is_a?(Hash) ? it : { it => {}} }.reduce({}, :merge).except(*hidden_associations)
      end

      # Don't call `super` because it's slow. It builds a list of every column for each record, even though we already know which ones we want.
      hash = [*attributes, *methods].to_h { |name| [name.to_s, read_attribute_for_serialization(name)] }

      serializable_add_includes(options) do |association, records, opts|
        hash[association.to_s] = records.respond_to?(:to_ary) ? records.to_ary.map { it.serializable_hash(opts) } : records.serializable_hash(opts)
      end

      hash
    end

    private

    # Don't include associated records the user isn't allowed to see (see `hide_invisible_includes!`).
    def serializable_add_includes(options = {})
      super do |association, records, opts|
        if records.respond_to?(:to_ary)
          yield association, records.to_ary.reject(&:hidden_from_api), opts.merge(nested: true)
        elsif !records.hidden_from_api
          yield association, records, opts.merge(nested: true)
        end
      end
    end
  end

  concerning :SearchMethods do
    class_methods do
      # The records that count as present in `has_<association>` searches. For example, `has_tag=true` ignores empty tags.
      def model_restriction
        all
      end

      def attribute_restriction(*)
        all
      end
    end
  end

  # Tells `with_timeout` that no default value was given, since nil is a valid default value.
  NO_DEFAULT = Object.new.freeze

  concerning :ActiveRecordExtensions do
    class_methods do
      def without_timeout(&block)
        with_timeout(0, &block)
      end

      # Set the statement timeout for the current connection.
      #
      # @rbs n: Integer | String -- The statement timeout, in milliseconds, or 0 for no timeout.
      def set_timeout(n)
        # Use exec_query instead of select_value, because the query cache would skip repeats of this query.
        connection.exec_query("SELECT set_config('statement_timeout', $1, false)", "SQL", [Integer(n).to_s])
      end

      # Run the block with the given statement timeout, then restore the previous timeout.
      #
      # @rbs n: Integer -- The statement timeout, in milliseconds, or 0 for no timeout.
      # @rbs default_value: untyped -- The value to return if the query times out. If not given, the timeout is raised.
      def with_timeout(n, default_value = NO_DEFAULT)
        # Read pg_settings, which gives the timeout in milliseconds instead of a string like "3s", with exec_query so the
        # query cache can't return a stale value.
        old_timeout = connection.exec_query("SELECT setting FROM pg_settings WHERE name = 'statement_timeout'").rows.first.first
        set_timeout(n)
        yield
      rescue ::ActiveRecord::QueryCanceled => e
        raise if default_value.equal?(NO_DEFAULT)

        DanbooruLogger.log(e, expected: true)
        default_value
      ensure
        begin
          set_timeout(old_timeout) if old_timeout
        rescue ::ActiveRecord::StatementInvalid => e
          # If the query failed inside a transaction, the timeout can't be restored until the transaction is rolled
          # back, which undoes the timeout change anyway.
          raise unless e.cause.is_a?(PG::InFailedSqlTransaction)
        end
      end

      # Like `with_timeout`, but runs the query in the background. Use this instead of `load_async` or `async_count` when
      # the timeout matters, because they use whatever timeout was last set on the connection they get from the pool.
      #
      # @rbs timeout: Integer -- The statement timeout, in milliseconds, or 0 for no timeout.
      # @rbs default: untyped -- The value to return if the query times out, or if no database connection is available.
      #   If not given, the error is raised.
      # @rbs return: Concurrent::Promises::Future[untyped, untyped] -- The result of the block.
      def async_query(timeout: 0, default: NO_DEFAULT, &block)
        # Share Rails' thread pool for async queries, unless it has 0 threads, because then the queries would never run.
        multithreaded = ActiveRecord.global_executor_concurrency.to_i > 0
        executor = multithreaded ? ActiveRecord.global_thread_pool_async_query_executor : :immediate

        Danbooru.async(executor) do
          # Without this, the pool's threads would hold on to their connections after the query is done.
          with_connection(prevent_permanent_checkout: true) do
            with_timeout(timeout, default, &block)
          end
        rescue ::ActiveRecord::ConnectionTimeoutError => e
          raise if default.equal?(NO_DEFAULT)

          DanbooruLogger.log(e)
          default
        end
      end

      def update!(*args)
        all.each { |record| record.update!(*args) }
      end

      def each_duplicate(*columns)
        return enum_for(:each_duplicate, *columns) unless block_given?

        group(columns).having("count(*) > 1").count.each do |values, count|
          hash = columns.zip(Array.wrap(values)).to_h
          yield count: count, **hash
        end
      end

      def destroy_duplicates!(*columns, log: true)
        each_duplicate(*columns) do |count:, **columns_with_values|
          records = where(columns_with_values).order(:id)
          dupes = records.drop(1)

          if log
            data = { keep: records.first.id, destroy: dupes.map(&:id), count: count, **columns_with_values }
            DanbooruLogger.info("Destroying duplicate #{self.name} #{dupes.map(&:id).join(", ")}", data)
          end

          dupes.each(&:destroy!)
        end
      end
    end

    # Like `update`, but locks the record before updating it.
    def locked_update(**args)
      with_lock do
        update(**args)
      end
    end

    # Save the record, but convert RecordNotUnique exceptions thrown by the database into
    # Rails validation errors. This way duplicate records only return one type of error.
    # This assumes the table only has one uniqueness constraint in the database.
    def save_if_unique(column)
      save
    rescue ActiveRecord::RecordNotUnique
      errors.add(column, :taken)
      false
    end
  end

  concerning :UserMethods do
    class_methods do
      def belongs_to_updater(**options)
        class_eval do
          belongs_to :updater, class_name: "User", **options
          before_validation do |rec|
            rec.updater_id = CurrentUser.id
          end
        end
      end
    end
  end

  concerning :DtextMethods do
    def dtext_shortlink(**_options)
      "#{self.class.name.underscore.tr("_", " ")} ##{id}"
    end
  end

  concerning :ConcurrencyMethods do
    class_methods do
      def parallel_find_each(**options, &block)
        # XXX We may deadlock if a transaction is open; do a non-parallel each.
        return find_each(&block) if connection.transaction_open?

        current_user = CurrentUser.user

        find_in_batches(error_on_ignore: true, **options) do |batch|
          batch.parallel_each do |record|
            # XXX The current user isn't inherited from the parent thread because the current user is a thread-local
            # variable. Hence, we have to set it explicitly in the child thread.
            CurrentUser.scoped(current_user) do
              yield record
            end
          end
        end
      end
    end
  end

  def revised?
    updated_at > created_at
  end

  def warnings
    @warnings ||= ActiveModel::Errors.new(self)
  end
end
