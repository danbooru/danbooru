# frozen_string_literal: true

# The toolbar above a gallery of thumbnails, with tabs for filtering the gallery on the left, and the thumbnail size menu
# and a link for switching between the gallery and another view on the right.
#
# The tabs are links to other pages. For tabs that switch between panels on the same page, use TabPanelComponent.
class GalleryToolbarComponent < ApplicationComponent
  attr_reader :preview_size, :mode, :alternate_mode

  delegate :grid_icon, :list_icon, to: :helpers

  renders_many :tabs, (lambda do |name, url, active: false|
    link_to(name, url, class: class_names("tab", "active-tab": active))
  end)

  # @rbs preview_size: String -- The current thumbnail size.
  # @rbs mode: String? -- The current view.
  # @rbs alternate_mode: String? -- The `mode` param of the page's other view, like "table", if it has one.
  def initialize(preview_size:, mode: nil, alternate_mode: nil)
    super
    @preview_size = preview_size
    @mode = mode
    @alternate_mode = alternate_mode
  end
end
