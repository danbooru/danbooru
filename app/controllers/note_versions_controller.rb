# frozen_string_literal: true

class NoteVersionsController < ApplicationController
  respond_to :html, :xml, :json

  def index
    @note_versions = authorize NoteVersion.paginated_search(params, max_limit: request.format.html? ? 200 : 1_000)
    @note_versions = @note_versions.includes(:updater) if request.format.html?
    @note = Note.find_by(id: search_params[:note_id]) if request.format.html? && search_params[:note_id].to_s.match?(/\A\d+\z/)

    respond_with(@note_versions)
  end

  def show
    @note_version = authorize NoteVersion.find(params[:id])
    respond_with(@note_version) do |format|
      format.html { redirect_to note_versions_path(search: { note_id: @note_version.note_id }) }
    end
  end
end
