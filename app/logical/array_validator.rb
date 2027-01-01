# frozen_string_literal: true

# A custom validator for checking each item of an array attribute with other validators.
#
# @example
#   validates :post_ids, array: { numericality: { only_integer: true }}
#   validates :other_names, array: { length: { maximum: 80 }}
#
# @see https://guides.rubyonrails.org/active_record_validations.html#custom-validators
class ArrayValidator < ActiveModel::EachValidator
  def initialize(options)
    super

    @validators = self.options.except(:if, :unless, :on, :except_on, :allow_blank, :allow_nil, :strict).map do |name, validator_options|
      validator_class = options[:class].const_get("#{name.to_s.camelize}Validator")
      validator_options = {} if validator_options == true
      validator_class.new(attributes: attributes, class: options[:class], **validator_options)
    end
  end

  # @rbs record: ApplicationRecord -- The model being validated.
  # @rbs attribute: Symbol -- The name of the array attribute being validated (e.g., :other_names).
  # @rbs value: Array[untyped]? -- The items of the array, after they're converted to the column's type.
  def validate_each(record, attribute, value)
    given_value = record.public_send(:"#{attribute}_before_type_cast")

    @validators.each do |validator|
      # Check numbers as they were given, because Rails converts "123abc" to 123. Arrays loaded from the database are
      # strings like "{1,2,3}" before they're converted, so those are checked after.
      use_given_value = validator.is_a?(ActiveModel::Validations::NumericalityValidator) && given_value.is_a?(Array)
      # The current items are checked too, because items appended in place aren't in the given value.
      items = use_given_value ? given_value + value.to_a : value.to_a

      items.uniq.each do |item|
        # Stop at the first error, including from an earlier `length` check, so huge lists aren't checked item by item.
        break if record.errors.include?(attribute)

        validator.validate_each(record, attribute, item)
      end
    end
  end
end
