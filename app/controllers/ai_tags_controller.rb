# frozen_string_literal: true

class AITagsController < ApplicationController
  respond_to :js, :html, :json, :xml

  def index
    @mode = params.fetch(:mode, "gallery")
    params[:search][:is_posted] ||= "true" if request.format.html?

    @ai_tags = authorize AITag.visible(CurrentUser.user).paginated_search(params, limit: per_page, count_pages: false)
    @ai_tags = @ai_tags.where.not(tag: Tag.deprecated).includes(:tag, media_asset: [:post, :replaced_posts]) if request.format.html?

    respond_with(@ai_tags)
  end

  # Add the tag to the post, or remove the tag from the post.
  def tag
    @ai_tag = authorize AITag.find_by!(media_asset_id: params[:media_asset_id], tag_id: params[:tag_id])
    @post = @ai_tag.post
    notice = nil

    @post.with_lock do
      authorize @ai_tag

      if params[:tag].present?
        @post.add_tag(params[:tag])
        notice = "Post ##{@post.id}: Reverted to [[#{params[:tag]}]]."
      elsif params[:mode] == "remove"
        @post.remove_tag(@ai_tag.tag.name)
        notice = "Post ##{@post.id}: Removed [[#{@ai_tag.tag.pretty_name}]]."
      else
        @post.add_tag(@ai_tag.tag.name)
        notice = "Post ##{@post.id}: Added [[#{@ai_tag.tag.pretty_name}]]."
      end

      @post.save || raise(ActiveRecord::Rollback)
    end

    @ai_tag.errors.add(:base, "Couldn't update post ##{@post.id}: #{@post.errors.full_messages.join("; ")}") if @post.errors.any?

    respond_with(@ai_tag, notice: notice)
  end
end
