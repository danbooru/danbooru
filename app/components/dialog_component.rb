# frozen_string_literal: true

# A dialog box with a title bar, a close button, and a resize handle. It's closed until `Dialog` in dialog.js opens it.
#
# Dialogs for links are returned by .js.erb views, which open them with `Danbooru.Dialog.open`. Dialogs that are part of
# the page, like the add to pool dialog, are rendered in the page and opened with `new Dialog(...).open()`.
class DialogComponent < ApplicationComponent
  attr_reader :title, :classes, :translucent, :html

  # @rbs title: String -- The text in the title bar.
  # @rbs classes: String? -- CSS classes for the dialog, like a width (`w-320px`). The default width is 700px.
  # @rbs translucent: bool -- Fade the dialog after the mouse leaves it, so content behind it stays visible.
  # @rbs **html: untyped -- HTML attributes for the dialog, like an `id`.
  def initialize(title:, classes: nil, translucent: false, **html)
    super
    @title = title
    @classes = classes
    @translucent = translucent
    @html = html
  end
end
