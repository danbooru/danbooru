# frozen_string_literal: true

# A "..." popup menu for a media asset, with links to download the file, copy its ID, and search for it on reverse
# image search sites.
class MediaAssetMenuComponent < ApplicationComponent
  attr_reader :media_asset

  # Extra items to add to the end of the menu.
  renders_many :items

  # @rbs media_asset: MediaAsset
  def initialize(media_asset:)
    super
    @media_asset = media_asset
  end

  def file_url #: String
    media_asset.original.file_url
  end
end
