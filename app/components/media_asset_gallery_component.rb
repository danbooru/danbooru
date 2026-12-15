# frozen_string_literal: true

class MediaAssetGalleryComponent < ApplicationComponent
  DEFAULT_SIZE = 180

  attr_reader :inline, :size, :classes

  renders_many :media_assets
  renders_one :footer

  def initialize(inline: false, size: DEFAULT_SIZE, classes: [])
    super
    @inline = inline
    @size = size.to_i.in?(MediaAssetPreviewComponent::SIZES) ? size.to_i : DEFAULT_SIZE
    @classes = classes
  end
end
