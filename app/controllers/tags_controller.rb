# frozen_string_literal: true

class TagsController < ApplicationController
  respond_to :html, :xml, :json

  def index
    if request.format.html?
      @tags = authorize Tag.paginated_search(params, defaults: { hide_empty: true })
    else
      @tags = authorize Tag.paginated_search(params)
    end

    @tags = @tags.includes(:consequent_aliases) if request.format.html?
    respond_with(@tags)
  end

  def show
    if request.variant.tooltip?
      raise ActiveRecord::RecordNotFound unless BetaFeature.enabled?("tag_tooltips", cookies)

      @tag = authorize Tag.eager_load(:aliased_tag, wiki_page: :artist).find(params.expect(:id))
    else
      @tag = authorize Tag.find(params.expect(:id))
    end

    respond_with(@tag) do |format|
      format.html.tooltip { render layout: false }
    end
  end

  def edit
    @tag = authorize Tag.find(params[:id])
    respond_with(@tag)
  end

  def update
    @tag = authorize Tag.find(params[:id])
    @tag.update(updater: CurrentUser.user, **permitted_attributes(@tag))
    respond_with(@tag)
  end
end
