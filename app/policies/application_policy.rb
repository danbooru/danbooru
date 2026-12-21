# frozen_string_literal: true

class ApplicationPolicy
  attr_reader :current_user, :record

  #: (User current_user, untyped record) -> void
  def initialize(current_user, record)
    @current_user = current_user
    @record = record
  end

  def index?
    true
  end

  def show?
    index?
  end

  def search?
    index?
  end

  def new?
    create?
  end

  def create?
    unbanned?
  end

  def edit?
    update?
  end

  def update?
    unbanned?
  end

  def destroy?
    update?
  end

  def unbanned?
    current_user.is_member? && !current_user.is_banned? && !current_user.is_restricted?
  end

  def policy(object)
    Pundit.policy!(current_user, object)
  end

  def permitted_attributes
    []
  end

  def permitted_attributes_for_create
    permitted_attributes
  end

  def permitted_attributes_for_update
    permitted_attributes
  end

  def permitted_attributes_for_new
    permitted_attributes_for_create
  end

  def permitted_attributes_for_edit
    permitted_attributes_for_update
  end

  # Returns the rate limit for a given action. Calls `rate_limit_for_<action>` if it exists, or `rate_limit_for_read` or
  # `rate_limit_for_write` if not.
  #
  # @rbs action: String -- The action being performed, e.g. "index", "show", "create", etc.
  # @rbs request: ActionDispatch::Request -- The HTTP request object.
  # @rbs return: Hash[untyped, untyped] -- The rate limit for the action. A hash with `rate` and `burst` keys. Should
  #   return an empty hash if there is no rate limit.
  def rate_limit(action, request)
    method = :"rate_limit_for_#{action}"

    if respond_to?(method)
      send(method, request:)
    elsif respond_to?(:rate_limit_for_read) && (request.get? || request.head?)
      send(:rate_limit_for_read, request:)
    elsif respond_to?(:rate_limit_for_write)
      send(:rate_limit_for_write, request:)
    else
      raise NotImplementedError, "No rate limit defined for '#{action}' in #{self.class.name}"
    end
  end

  # The default rate limit for read actions if no more specific limit is defined. By default, there is no limit.
  def rate_limit_for_read(request: nil)
    {}
  end

  # The default rate limit for write actions if no more specific rate limit is defined.
  def rate_limit_for_write(request: nil)
    { rate: current_user.api_regen_multiplier, burst: 200 }
  end

  # The list of attributes the user can search by. Each entry is either an attribute name, which can be searched with
  # every operator, or a `{ name => :exact }` hash, which only allows exact matches. Exact matches should be used for
  # secret values like hashes, so they can't be guessed one character at a time with wildcard or range searches.
  #
  # @example
  #   [:id, :created_at, :uploader, { md5: :exact }]
  #
  # @see ApplicationRecord#search
  # @see app/logical/concerns/searchable.rb
  def searchable_attributes
    []
  end

  # The searchable attributes as a hash of attribute names to search modes.
  #
  # @example
  #   search_modes # => { id: :all, created_at: :all, uploader: :all, md5: :exact }
  def search_modes
    searchable_attributes.map do |attribute|
      if attribute.is_a?(Hash)
        attribute
      else
        { attribute => :all }
      end
    end.reduce({}, :merge)
  end

  # Restrict the relation to the records the user is allowed to see. By default, all records are visible.
  #
  #: (ActiveRecord::Relation relation) -> ActiveRecord::Relation
  # @see ApplicationRecord.visible
  def visible(relation)
    relation
  end

  # When a user performs a search, this method is used to filter out results
  # that are hidden from the user based on what they're searching for. For
  # example, if a user searches for post flags by flagger name, they can see
  # their own flags, and if they're a moderator they can see flags on other
  # users' uploads, but they can't see flags on their own uploads.
  #
  # @rbs relation: ActiveRecord::Relation -- The current search.
  # @rbs attribute: Symbol? -- The name of the attribute being searched by the user.
  #
  # @see ApplicationRecord#search
  # @see app/logical/concerns/searchable.rb
  def visible_for_search(relation, attribute = nil)
    relation
  end

  # The list of attributes that are permitted to be returned by the API.
  def api_attributes
    record.class.column_names.map(&:to_sym)
  end

  # The list of attributes that are permitted to be used as data-* attributes
  # in tables and in the <body> tag on show pages.
  def html_data_attributes
    data_attributes = record.class.columns.filter_map do |column|
      column.name.to_sym if column.type.in?(%i[integer boolean datetime float uuid interval]) && !column.array?
    end

    api_attributes & data_attributes
  end
end
