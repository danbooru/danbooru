# frozen_string_literal: true

# This component is used to render a DText editor within a form.
class DtextEditorComponent < ApplicationComponent
  # How long to wait for the DText preview to load, in milliseconds, before giving up and reverting to edit mode.
  PREVIEW_TIMEOUT_MS = 5_000

  attr_reader :input_name, :form, :editor_html, :input_html

  delegate :eye_icon, :bold_icon, :italic_icon, :strikethrough_icon, :underline_icon, :exclamation_icon, :search_icon,
           :folder_open_icon, :quote_icon, :code_icon, :double_brackets_icon, :no_double_brackets_icon, :horizontal_line_icon,
           :add_reaction_icon, to: :helpers

  # @rbs input_name: String | Symbol -- The name attribute for the <input> or <textarea> element.
  # @rbs form: SimpleForm::FormBuilder -- The form builder instance.
  # @rbs editor_html: Hash[untyped, untyped] -- Additional HTML options for the <div class="dtext-editor"> wrapper
  #   element.
  # @rbs input_html: Hash[untyped, untyped] -- Additional HTML options for the <input> or <textarea> element.
  def initialize(input_name:, form:, editor_html: {}, input_html: {})
    super
    @input_name = input_name
    @form = form
    @editor_html = editor_html.to_h
    @input_html = input_html.to_h
  end

  # The DText object associated with the editor.
  def dtext #: DText
    form.object.send("dtext_#{input_name}")
  end

  # The list of the current site's domain names. Used for determining which links belong to the current site.
  def domains #: Array[String]
    [dtext.domain, *dtext.alternate_domains].compact_blank.uniq
  end

  # Whether the DText field is a single-line <input> or a multi-line <textarea>.
  def inline? #: bool
    dtext.inline
  end

  # Whether media embeds are enabled for the DText field.
  def media_embeds? #: bool
    dtext.media_embeds
  end

  # The maximum number of media embeds allowed in the field, or nil if there's no limit.
  def max_embeds #: Integer?
    form.object.class.validators_on(input_name).grep(DtextValidator).filter_map(&:max_embeds).first
  end

  # The current length of the field's value, used to initialize the character counter.
  def current_length #: Integer
    form.object.send(input_name).to_s.length
  end
end
