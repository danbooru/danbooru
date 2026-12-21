# frozen_string_literal: true

# A list whose items can be reordered by dragging. On mouse/pen, items drag immediately; on touchscreens,
# press and hold an item to start dragging so normal swipes still scroll the page.
class SortableComponent < ApplicationComponent
  renders_many :items

  attr_reader :classes, :html

  # @rbs classes: String? -- Extra CSS classes for the list.
  # @rbs **html: untyped -- Extra HTML attributes for the `<ul>` element.
  def initialize(classes: nil, **html)
    super
    @classes = classes
    @html = html
  end
end
