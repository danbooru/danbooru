# frozen_string_literal: true

class PoolsController < ApplicationController
  respond_to :html, :xml, :json
  respond_to :js, except: :gallery

  def index
    if request.format.html?
      @pools = authorize Pool.paginated_search(params, count_pages: true, defaults: { is_deleted: false })
    else
      @pools = authorize Pool.paginated_search(params, count_pages: true)
    end

    respond_with(@pools)
  end

  def show
    @pool = authorize Pool.find(params[:id])
    @posts = @pool.posts.includes(:media_asset).paginate(params[:page], limit: per_page, count: @pool.post_count)
    respond_with(@pool)
  end

  def new
    @pool = authorize Pool.new(permitted_attributes(Pool))
    respond_with(@pool)
  end

  def edit
    @pool = authorize Pool.find(params[:id])
    respond_with(@pool)
  end

  def gallery
    defaults = {}

    if search_params.blank?
      defaults[:category] = "series"
    end

    if request.format.html?
      defaults[:is_deleted] = false
    end

    @pools = authorize Pool.paginated_search(params, limit: per_page, defaults: defaults)
    @cover_posts = Pool.cover_posts(@pools, current_user) if request.format.html?
    respond_with(@pools)
  end

  def create
    @pool = authorize Pool.new(permitted_attributes(Pool))
    @pool.save

    respond_with(@pool, notice: "Pool created")
  end

  def update
    @pool = Pool.find(params[:id])
    @pool.with_lock do
      authorize @pool
      @pool.update(permitted_attributes(@pool))
    end

    respond_with(@pool, notice: "Pool updated")
  end

  def destroy
    @pool = Pool.find(params[:id])
    @pool.with_lock do
      authorize @pool
      @pool.update(is_deleted: true)
      @pool.create_mod_action_for_delete
    end

    respond_with(@pool, notice: "Pool deleted")
  end

  def undelete
    @pool = Pool.find(params[:id])
    @pool.with_lock do
      authorize @pool
      @pool.update(is_deleted: false)
      @pool.create_mod_action_for_undelete
    end

    respond_with(@pool, notice: "Pool undeleted")
  end

  def revert
    @pool = authorize Pool.find(params[:id])
    @version = @pool.versions.find(params.expect(:version_id))
    @pool.with_lock do
      authorize @pool
      @pool.revert_to(@version, attributes: policy(@pool).permitted_attributes_for_update)
    end

    respond_with(@pool, notice: "Pool reverted") do |format|
      format.js
    end
  end

  private

  def item_matches_params(pool)
    if params[:search][:name_contains]
      Pool.normalize_name_for_search(pool.name) == Pool.normalize_name_for_search(params[:search][:name_contains])
    else
      true
    end
  end
end
