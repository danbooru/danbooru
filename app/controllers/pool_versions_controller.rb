# frozen_string_literal: true

class PoolVersionsController < ApplicationController
  respond_to :html, :xml, :json

  def index
    @pool_versions = authorize PoolVersion.paginated_search(params)
    @pool_versions = @pool_versions.includes(:updater, :pool) if request.format.html?

    respond_with(@pool_versions)
  end

  def search
    authorize PoolVersion
  end

  def diff
    @pool_version = authorize PoolVersion.find(params[:id])
  end
end
