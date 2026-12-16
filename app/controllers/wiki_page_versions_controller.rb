# frozen_string_literal: true

class WikiPageVersionsController < ApplicationController
  respond_to :html, :xml, :json
  layout "sidebar"

  def index
    @wiki_page_versions = authorize WikiPageVersion.paginated_search(params, max_limit: request.format.html? ? 200 : 1_000)
    @wiki_page_versions = @wiki_page_versions.includes(:updater, :wiki_page) if request.format.html?

    respond_with(@wiki_page_versions)
  end

  def show
    @wiki_page_version = authorize WikiPageVersion.find(params[:id])
    respond_with(@wiki_page_version)
  end

  def diff
    if params[:thispage].blank? || params[:otherpage].blank?
      page_param = params[:thispage].present? ? :thispage : :otherpage
      if params[page_param].blank?
        redirect_back fallback_location: wiki_pages_path, notice: "You must select at least one version to diff"
        skip_authorization
        return
      end
      @thispage = authorize WikiPageVersion.find(params.expect(page_param))
      @otherpage = @thispage.previous
    else
      @thispage = authorize WikiPageVersion.find(params.expect(:thispage))
      @otherpage = WikiPageVersion.find(params.expect(:otherpage))
      if @thispage.id < @otherpage.id
        @thispage, @otherpage = @otherpage, @thispage
      end
    end

    @wiki_page_version = @thispage

    respond_with([@thispage, @otherpage])
  end
end
