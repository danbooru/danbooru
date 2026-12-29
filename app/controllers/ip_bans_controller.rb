# frozen_string_literal: true

class IpBansController < ApplicationController
  requires_reauthentication
  respond_to :html, :xml, :json

  def index
    @ip_bans = authorize IpBan.paginated_search(params, max_limit: 100, count_pages: true)
    @ip_bans = @ip_bans.includes(:creator) if request.format.html?

    respond_with(@ip_bans)
  end

  def show
    @ip_ban = authorize IpBan.visible(current_user).find(params[:id])

    respond_with(@ip_ban) do |format|
      format.html { redirect_to ip_bans_path(search: { id: @ip_ban.id }) }
    end
  end

  def new
    @ip_ban = authorize IpBan.new(permitted_attributes(IpBan))
    respond_with(@ip_ban)
  end

  def create
    @ip_ban = authorize IpBan.new(creator: current_user, **permitted_attributes(IpBan))
    @ip_ban.save
    respond_with(@ip_ban, location: ip_bans_path)
  end

  def update
    @ip_ban = authorize IpBan.visible(current_user).find(params[:id])
    @ip_ban.update(permitted_attributes(@ip_ban))

    respond_with(@ip_ban, location: ip_bans_path)
  end
end
