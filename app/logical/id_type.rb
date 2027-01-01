# frozen_string_literal: true

# A type for IDs given by users. Rails' integer type ignores everything after the number, so `Post.find("123abc")` would
# find post #123. This type treats IDs that aren't whole numbers as nil instead, so they don't match anything.
#
# @example
#   attribute :post_id, :id
#   attribute :id, :id, limit: 8 # For bigint columns.
#
# @see config/initializers/types.rb
# @see https://api.rubyonrails.org/classes/ActiveModel/Type/Integer.html
class IdType < ActiveRecord::Type::Integer
  # Convert an ID given by the user to an integer, or to nil if it's not a whole number.
  #
  # @example
  #   cast("123")    => 123
  #   cast("123abc") => nil
  #   cast(1.5)      => nil
  #   cast(true)     => nil
  #
  # @rbs value: untyped -- The ID.
  # @rbs return: Integer?
  def cast(value)
    case value
    when Integer
      value
    when String
      # A bigint has at most 19 digits. Longer strings are refused because converting them is slow.
      value.to_i if value.strip.match?(/\A\d{1,19}\z/)
    end
  end

  # Convert an ID used in a query to an integer.
  #
  # @rbs value: untyped -- The ID.
  # @rbs return: Integer?
  def serialize(value)
    super(cast(value))
  end

  # Count setting an empty ID to one that isn't a whole number as a change, so `if: :parent_id_changed?` validations run.
  #
  # @rbs old_value: Integer? -- The original ID.
  # @rbs new_value: Integer? -- The new ID, after it's cast.
  # @rbs new_value_before_type_cast: untyped -- The new ID, as it was given.
  # @rbs return: bool
  def changed?(old_value, new_value, new_value_before_type_cast)
    super || (new_value.nil? && !new_value_before_type_cast.to_s.strip.empty?)
  end
end
