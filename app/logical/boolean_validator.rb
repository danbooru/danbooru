# frozen_string_literal: true

# A custom validator for ensuring a boolean attribute is set to true or false. Rails converts any unknown string to true,
# including "no", so this checks the value as it was given, not the converted one.
#
# @example
#   validates :is_deleted, boolean: true
#
# @see https://guides.rubyonrails.org/active_record_validations.html#custom-validators
class BooleanValidator < ActiveModel::EachValidator
  # @rbs record: ApplicationRecord -- The model being validated.
  # @rbs attribute: Symbol -- The name of the boolean attribute being validated (e.g., :is_deleted).
  # @rbs given_value: untyped -- The attribute's value, which is only the value that was given if it's an `attr_accessor`.
  def validate_each(record, attribute, given_value)
    # A plain `attr_accessor` has no type, so its value is still the one that was given.
    if record.respond_to?(:"#{attribute}_came_from_user?")
      return if !record.public_send(:"#{attribute}_came_from_user?")

      given_value = record.public_send(:"#{attribute}_before_type_cast")
    end

    value = ActiveModel::Type::Boolean.new.cast(given_value)

    if value != false && !given_value.to_s.truthy?
      record.errors.add(attribute, "must be true or false")
    end
  end
end
