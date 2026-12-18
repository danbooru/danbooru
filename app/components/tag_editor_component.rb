# frozen_string_literal: true

# The tag box used to edit a post's tags, with a label and a tag counter above it.
class TagEditorComponent < ApplicationComponent
  attr_reader :form, :value, :input_html

  renders_one :header

  # @rbs form: SimpleForm::FormBuilder -- The post's form.
  # @rbs value: String -- The text in the tag box.
  # @rbs input_html: Hash[untyped, untyped] -- Additional HTML options for the <textarea>.
  def initialize(form:, value: "", input_html: {})
    super
    @form = form
    @value = value.to_s
    @input_html = input_html
  end

  # The limits, category prefixes, and metatags passed to the ColoredTagInput Javascript.
  def colored_tag_input_options #: Hash[untyped, untyped]
    {
      maxTags: Post::MAX_TAG_COUNT,
      maxTagLength: TagNameValidator::MAX_TAG_LENGTH,
      maxLength: 50_000, # Longer text (e.g. a pasted blob) isn't a real tag list, so it's shown uncolored.
      maxLookups: 200, # Stop looking up tags after this many names.
      maxUrlLength: 4_000, # Well under the 8KB max URL length (see config/puma.rb).
      categoryPrefixes: TagCategory.mapping, # e.g. { "art" => 1, "char" => 4, ... }
      # Edit metatags without `-` and category prefixes, which the Javascript strips before checking for metatags.
      metatags: (PostEdit::METATAGS - PostEdit::CATEGORIZATION_METATAGS).map { |name| name.delete_prefix("-") }.uniq,
    }
  end
end
