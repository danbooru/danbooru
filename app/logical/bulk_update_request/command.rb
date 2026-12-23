# frozen_string_literal: true

# Abstract base class representing a single parsed line in a Bulk Update Request script.
#
# Subclasses must implement:
# * `#self.regex` — a Regexp with named captures matching the command syntax
# * `initialize(params)` — accepts a hash of named capture values from the regex match
# * `validate(context:, errors:, approver:)` — adds validation errors to `errors`
# * `to_dtext` — returns a dtext string representation of the command
# * `affected_tags` — returns an array of tag names touched by this command
# * `searched_pools` (optional) — returns an array of pools whose posts are searched by this command
# * `edited_pools` (optional) — returns an array of pools changed by this command
# * `process!(approver:, forum_topic:, approved_at:)` — executes the command
#
# The `self.parse` factory method tries each subclass regex against a raw script line
# and returns a new instance on the first match, or an `InvalidLine` if none match.
class BulkUpdateRequest::Command
  # True if all command subclasses have been loaded and don't need to be loaded again.
  class_attribute :subclasses_loaded, default: false

  # The autoloader used to load BulkUpdateRequest::Command subclasses.
  class_attribute :autoloader, default: Zeitwerk::Loader

  # The regex used to match this command's syntax; must use named captures.
  def self.regex #: Regexp
    raise NotImplementedError
  end

  # @rbs params: Hash[untyped, untyped] -- named capture values from the regex match
  def initialize(params)
    raise NotImplementedError
  end

  # Validate the command and add any errors to `errors`.
  #
  # @rbs context: :request | :approval -- `:request` when the BUR is created or edited; `:approval` when it is approved.
  #   Some validations only run on `:request`.
  # @rbs errors: ActiveModel::Errors -- error collector to add messages to
  # @rbs approver: untyped -- the user approving the BUR when `context` is `:approval`, otherwise nil
  def validate(context:, errors:, approver:)
    raise NotImplementedError
  end

  # Execute the command.
  #
  # @rbs approver: User -- the user approving the BUR
  # @rbs forum_topic: ForumTopic? -- the forum topic associated with the BUR
  # @rbs approved_at: Time? -- when the BUR was approved, which some commands use to detect post-approval modifications
  def process!(approver:, forum_topic:, approved_at:)
    raise NotImplementedError
  end

  # A dtext representation of this command.
  def to_dtext #: String
    raise NotImplementedError
  end

  # The names of all tags affected by this command.
  def affected_tags #: Array[String]
    raise NotImplementedError
  end

  # The pools whose posts are searched by this command.
  def searched_pools #: Array[Pool]
    []
  end

  # The pools changed by this command.
  def edited_pools #: Array[Pool]
    []
  end

  # @rbs tags: Array[Tag]? -- preloaded tags to look up instead of querying individually. Used to filter for approvable
  #   BURs by the controller without hitting n+1 issues.
  # @rbs return: Integer -- the minimum level that can approve this command
  # @see User::Levels
  def approval_level(tags: nil) # rubocop:disable Lint/UnusedMethodArgument
    User::Levels::ADMIN
  end

  # Checks if a line matches any known command by comparing it to its respective regex.
  #
  # @rbs line: String -- a single line from a BUR script
  # @rbs return: BulkUpdateRequest::Command -- a command instance, or InvalidLine if the line doesn't match
  def self.parse(line)
    commands.each do |command|
      match = command.regex.match(line)
      next unless match

      return command.new(match.named_captures.with_indifferent_access)
    end

    BulkUpdateRequest::Command::InvalidLine.new(line: line)
  end

  # The set of parseable command subclasses, excluding InvalidLine. Loaded lazily on demand.
  def self.commands #: Array[singleton(BulkUpdateRequest::Command)]
    self.subclasses_loaded ||= autoloader&.eager_load_namespace(BulkUpdateRequest::Command).present?
    BulkUpdateRequest::Command.descendants.reject { |k| k == BulkUpdateRequest::Command::InvalidLine }
  end

  # Returns a random negative ID for rows inserted during BUR validation, so PostgreSQL sequences aren't advanced
  # before the validation transaction rolls back and concurrent validations don't contend on the same ID.
  def self.next_simulated_id
    -Random.rand(1..2_147_483_647)
  end
end
