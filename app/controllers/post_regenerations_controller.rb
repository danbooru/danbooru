# frozen_string_literal: true

class PostRegenerationsController < ApplicationController
  respond_to :xml, :json, :html

  def create
    raise ActionController::BadRequest, "category parameter must be a string" unless params[:category].nil? || params[:category].is_a?(String)

    @post = authorize Post.find(params.expect(:post_id)), :regenerate?
    @post.regenerate_later!(params[:category], current_user)

    respond_with(@post, notice: "Post regeneration scheduled, press Ctrl+F5 in a few seconds to refresh the image")
  end
end
