# frozen_string_literal: true

module HasBitFlags
  extend ActiveSupport::Concern

  # NOTE: the ordering of attributes has to be fixed#
  # new attributes should be appended to the end.
  def has_bit_flags(attributes, field: :bit_flags)
    # A module, so that the model's own methods can call these ones with `super`.
    include(Module.new do
      def reload(...)
        @bit_flags_before_type_cast = nil
        super
      end

      # Rails calls this after the record is saved.
      def changes_applied
        @bit_flags_before_type_cast = nil
        super
      end
    end)

    attributes.each.with_index do |attribute, i|
      bit_flag = 1 << i
      field_was = "#{field}_was"

      define_method(attribute) do
        send(field) & bit_flag > 0
      end

      define_method("#{attribute}?") do
        send(field) & bit_flag > 0
      end

      define_method("#{attribute}_was") do
        send(field_was) & bit_flag > 0
      end

      define_method("#{attribute}_was?") do
        send(field_was) & bit_flag > 0
      end

      define_method("#{attribute}=") do |val|
        @bit_flags_before_type_cast = { **@bit_flags_before_type_cast.to_h, attribute.to_s => val }

        if ActiveModel::Type::Boolean.new.cast(val)
          send("#{field}=", send(field) | bit_flag)
        else
          send("#{field}=", send(field) & ~bit_flag)
        end
      end

      # BooleanValidator uses these to check the value as it was given, like it does for normal boolean attributes.
      define_method("#{attribute}_before_type_cast") do
        send("#{attribute}_came_from_user?") ? @bit_flags_before_type_cast[attribute.to_s] : send(attribute)
      end

      # The field is checked too, because it's no longer from the user after `restore_attributes`.
      define_method("#{attribute}_came_from_user?") do
        @bit_flags_before_type_cast.to_h.key?(attribute.to_s) && send("#{field}_came_from_user?")
      end
    end

    # bit_prefs_match
    define_singleton_method("#{field}_match") do |flag, value|
      value = value ? 1 : 0
      bits = attributes.length
      bit_index = bits - attributes.index(flag.to_s) - 1

      where(sanitize_sql(["get_bit(#{table_name}.#{field}::bit(?), ?) = ?", bits, bit_index, value]))
    end
  end
end
