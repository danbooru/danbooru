# frozen_string_literal: true

module Danbooru
  # The form builder used by `edit_form_for`. Adds standard form buttons.
  class FormBuilder < SimpleForm::FormBuilder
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
