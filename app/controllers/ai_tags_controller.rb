# frozen_string_literal: true

class AITagsController < ApplicationController
  respond_to :js, :html, :json, :xml

  def index
    @mode = params.fetch(:mode, "gallery")
    params[:search].reverse_merge!(is_posted: "true") if request.format.html?

    @ai_tags = authorize AITag.visible(current_user).paginated_search(params, limit: per_page, count_pages: false)
    @ai_tags = @ai_tags.where.not(tag: Tag.deprecated).includes(:tag, media_asset: [:post, :replaced_posts]) if request.format.html?

    respond_with(@ai_tags)
  end

  # Add the tag to the post, or remove the tag from the post.
  def tag
    raise ActionController::BadRequest, "tag parameter must be a string" unless params[:tag].nil? || params[:tag].is_a?(String)

    @ai_tag = authorize AITag.find_by!(media_asset_id: params[:media_asset_id], tag_id: params[:tag_id])
    @post = @ai_tag.post
    tag = params[:tag]
    notice = nil

    @post.with_lock do
      authorize @ai_tag

      if tag.present?
        @ai_tag.update_post(add: tag)
        notice = "Post ##{@post.id}: Reverted to [[#{tag}]]."
      elsif params[:mode] == "remove"
        @ai_tag.update_post(remove: @ai_tag.name)
        notice = "Post ##{@post.id}: Removed [[#{@ai_tag.tag.pretty_name}]]."
      else
        @ai_tag.update_post(add: @ai_tag.name)
        notice = "Post ##{@post.id}: Added [[#{@ai_tag.tag.pretty_name}]]."
      end

      raise ActiveRecord::Rollback if @post.errors.any?
    end

    respond_with(@ai_tag, notice: notice)
  end
end
