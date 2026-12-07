# frozen_string_literal: true

# The tag box used to edit a post's tags, with a label and a tag counter above it. Any content passed in a block is
# shown next to the label.
class TagEditorComponent < ApplicationComponent
  attr_reader :form, :value, :input_html

  # @param form [SimpleForm::FormBuilder] The post's form.
  # @param value [String] The text in the tag box.
  # @param input_html [Hash] Additional HTML options for the <textarea>.
  def initialize(form:, value: "", input_html: {})
    super
    @form = form
    @value = value.to_s
    @input_html = input_html
  end
end
