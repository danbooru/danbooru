# frozen_string_literal: true

# This component is used to render notices, which are short temporary messages displayed at the top of the page. This
# is also known as a "toast" or "snack bar" in other component systems.
#
# Danbooru has a single global notice that can be triggered by Javascript with `Danbooru.Notice.info("message")`.
class NoticeComponent < ApplicationComponent
  attr_reader :type, :autoclose

  # @param dtext [String] The DText-formatted message to display in the notice.
  # @param type [Symbol] The type of notice (`:info` or `:error`).
  # @param autoclose [Boolean] Whether the notice closes by itself after a few seconds.
  def initialize(dtext, type: :info, autoclose: false)
    super
    @dtext = dtext
    @type = type
    @autoclose = autoclose
  end

  # @return [String, nil] The HTML-formatted message to display in the notice, or nil if no message is set.
  def message
    @message ||= format_text(@dtext, inline: true) if @dtext.present?
  end
end
