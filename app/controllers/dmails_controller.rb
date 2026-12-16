# frozen_string_literal: true

class DmailsController < ApplicationController
  respond_to :html, :xml, :js, :json
  after_action :no_store

  def index
    @dmails = authorize Dmail.where(owner: CurrentUser.user).paginated_search(params, count_pages: true)
    @dmails = @dmails.includes(:owner, :to, :from) if request.format.html?

    respond_with(@dmails)
  end

  def show
    if params[:key].present?
      @dmail = Dmail.find_signed!(params.expect(:key).to_s, purpose: "dmail_link")
      skip_authorization
    else
      @dmail = authorize Dmail.find(params[:id])
    end

    if request.format.html? && @dmail.owner == CurrentUser.user
      @dmail.update!(is_read: true)
    end

    respond_with(@dmail)
  end

  def new
    if params[:respond_to_id]
      parent = authorize Dmail.find(params.expect(:respond_to_id)), :show?
      @dmail = parent.build_response(forward: params[:forward])
    else
      @dmail = authorize Dmail.new(permitted_attributes(Dmail))
    end

    respond_with(@dmail)
  end

  def create
    @dmail = authorize(Dmail).create_split(from: CurrentUser.user, **permitted_attributes(Dmail))
    respond_with(@dmail)
  end

  def update
    @dmail = authorize Dmail.find(params[:id])
    @dmail.update(permitted_attributes(@dmail))

    respond_with(@dmail, notice: "Dmail updated")
  end

  def mark_all_as_read
    @dmails = authorize(Dmail).mark_all_as_read(CurrentUser.user)
    respond_with(@dmails, location: dmails_path)
  end
end
