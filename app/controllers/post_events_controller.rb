# frozen_string_literal: true

class PostEventsController < ApplicationController
  respond_to :html, :xml, :json

  def index
    @post = params[:post_id] ? Post.find(params.expect(:post_id)) : Post.find_by(id: search_param(:post_id))
    @post_events = authorize PostEvent.paginated_search(params, defaults: { post_id: @post&.id }, count_pages: @post.present?)
    if request.format.html?
      @post_events = @post_events.includes(:creator, :post, model: [:post, :media_asset, :old_media_asset])
      @dtext_references = DText.preprocess(@post_events.filter_map(&:dtext))
    else
      @post_events = @post_events.includes(model: :post)
    end

    respond_with(@post_events)
  end
end
