# frozen_string_literal: true

# A "..." popup menu for a media asset, with links to download the file, copy its ID, and search for it on reverse
# image search sites.
class MediaAssetMenuComponent < ApplicationComponent
  attr_reader :media_asset, :current_user

  # Extra items to add to the end of the menu.
  renders_many :items

  # @rbs media_asset: MediaAsset
  # @rbs current_user: User
  def initialize(media_asset:, current_user:)
    super
    @media_asset = media_asset
    @current_user = current_user
  end

  def file_url #: String
    media_asset.original.file_url(user: current_user)
  end
end
