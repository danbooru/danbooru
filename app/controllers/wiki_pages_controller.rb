# frozen_string_literal: true

class WikiPagesController < ApplicationController
  respond_to :html, :xml, :json, :js
  layout "sidebar"

  def index
    if params[:title].present?
      authorize WikiPage
      redirect_to wiki_pages_path(search: { title_normalize: params[:title] }, redirect: true)
    else
      @wiki_pages = authorize WikiPage.paginated_search(params)
      @wiki_pages = @wiki_pages.includes(:tag) if request.format.html?
      respond_with(@wiki_pages)
    end
  end

  def show
    if request.variant.tooltip?
      raise ActiveRecord::RecordNotFound unless BetaFeature.enabled?("tag_tooltips", cookies)

      @wiki_page, _found_by = WikiPage.eager_load(:artist).find_by_id_or_title(params.expect(:id))
      raise ActiveRecord::RecordNotFound if @wiki_page.blank?

      authorize @wiki_page
      respond_with(@wiki_page) do |format|
        format.html.tooltip { render layout: false }
      end
    else
      @wiki_page, found_by = WikiPage.find_by_id_or_title(params[:id])
      authorize @wiki_page, policy_class: WikiPagePolicy
      raise PageRemovedError if request.format.html? && @wiki_page&.artist.present? && @wiki_page.artist.is_banned? && !policy(@wiki_page.artist).can_view_banned?

      if request.format.html? && @wiki_page.blank? && found_by == :title
        @wiki_page = WikiPage.new(title: params[:id])
        respond_with @wiki_page, status: 404
      elsif request.format.html? && @wiki_page.present? && found_by == :id
        redirect_to @wiki_page
      elsif @wiki_page.blank?
        raise ActiveRecord::RecordNotFound
      else
        respond_with(@wiki_page)
      end
    end
  end

  def new
    @wiki_page = authorize WikiPage.new(permitted_attributes(WikiPage))
    respond_with(@wiki_page)
  end

  def edit
    @wiki_page = find_wiki_page
    authorize @wiki_page
    respond_with(@wiki_page)
  end

  def create
    @wiki_page = authorize WikiPage.new(permitted_attributes(WikiPage))
    @wiki_page.save
    respond_with(@wiki_page)
  end

  def update
    @wiki_page = find_wiki_page
    @wiki_page.attributes = permitted_attributes(@wiki_page)
    authorize(@wiki_page).save

    notice = @wiki_page.warnings.full_messages.join(".\n \n") if @wiki_page.warnings.any?
    respond_with(@wiki_page, notice: notice)
  end

  def destroy
    @wiki_page = find_wiki_page
    authorize @wiki_page

    @wiki_page.update(is_deleted: true)
    respond_with(@wiki_page)
  end

  def revert
    @wiki_page = find_wiki_page
    authorize @wiki_page

    @version = @wiki_page.versions.find(params.expect(:version_id))
    @wiki_page.revert_to(@version, attributes: policy(@wiki_page).permitted_attributes_for_update)

    respond_with(@wiki_page, notice: "Page was reverted")
  end

  def show_or_new
    authorize WikiPage

    if params[:title].blank?
      redirect_to new_wiki_page_path(permitted_attributes(WikiPage))
    else
      redirect_to wiki_page_path(params[:title])
    end
  end

  private

  def find_wiki_page
    wiki_page, _found_by = WikiPage.find_by_id_or_title(params[:id])
    wiki_page or raise ActiveRecord::RecordNotFound
  end

  def item_matches_params(wiki_page)
    if params[:search][:title_normalize]
      wiki_page.title == WikiPage.normalize_title(params[:search][:title_normalize])
    else
      true
    end
  end
end
