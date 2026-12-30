# frozen_string_literal: true

module Danbooru
  # The form builder used by `edit_form_for`. Adds standard form buttons, and shows each error only once, either under its
  # field or above the form.
  class FormBuilder < SimpleForm::FormBuilder
    # Build a field. Its errors are only shown under it if the form uses `errors: :field`.
    #
    # @rbs attribute_name: Symbol -- the name of the attribute to edit
    # @rbs options: Hash[Symbol, untyped] -- options passed to SimpleForm
    # @rbs return: ActiveSupport::SafeBuffer
    def input(attribute_name, options = {}, &)
      errors = object.try(:errors)&.where(attribute_name)

      # List the errors of hidden fields above the form, since they'd be hidden along with the field.
      if errors.present? && options[:as] != :hidden && options[:error] != false
        if root.options[:errors] == :field
          root.field_errors.concat(errors)
          options = options.merge(error: template.format_text(errors.map(&:full_message).to_sentence, inline: true))
        else
          options = options.merge(error: false)
        end
      end

      super
    end

    # The errors to list above the form, because they aren't shown under a field.
    def form_errors #: Array[ActiveModel::Error]
      # `accepts_nested_attributes_for` copies a nested record's errors to its parent, wrapped in a NestedError.
      object.errors.reject { |error| (error.try(:inner_error) || error).in?(field_errors) }
    end

    # The errors shown under a field so far, including the fields of nested records.
    def field_errors #: Array[ActiveModel::Error]
      @field_errors ||= []
    end

    # The builder of the outermost form, if this is the builder of a nested record's fields.
    def root #: FormBuilder
      options[:parent_builder]&.root || self
    end

    # Build a primary submit button.
    #
    # @rbs label: String? -- a fixed label, used for both new and existing records
    # @rbs create: String -- the label for new records
    # @rbs update: String -- the label for existing records
    # @rbs **options: untyped -- options passed to `submit`
    def submit_button(label = nil, create: "Create", update: "Update", **options)
      label ||= object.try(:persisted?) ? update : create
      submit(label, class: "button-primary", **options)
    end

    # Build a cancel button. The page's Javascript handles the click.
    #
    # @rbs label: String -- the button label
    # @rbs **options: untyped -- options passed to `button`
    def cancel_button(label = "Cancel", **options)
      button(:button, label, type: :button, name: :cancel, class: "button-outline-primary", **options)
    end
  end
end
