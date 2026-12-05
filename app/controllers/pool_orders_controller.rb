# frozen_string_literal: true

class PoolOrdersController < ApplicationController
  respond_to :html, :json, :js

  def edit
    @pool = authorize Pool.find(params[:pool_id])
    respond_with(@pool)
  end
end
