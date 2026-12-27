# frozen_string_literal: true

class SourcesController < ApplicationController
  respond_to :js, :json, :xml, :html

  def show
    authorize :source, policy_class: SourcePolicy

    url = params.expect(:url).to_s if params[:url].present?
    ref = params.expect(:ref).to_s if params[:ref].present?
    @source = Source::Extractor.find(url, ref, fetch_unknown_sites: known_source?) if url.present?
    @mode = params[:mode] || "card"

    respond_with(@source.to_h) do |format|
      format.xml { render xml: @source.to_h.to_xml(root: "source") }
      format.json { render json: @source.to_h.to_json }
    end
  end

  private

  # True if the URL is the source of an upload or post the user can see. The upload form and the post edit page need the
  # source data for these even if they're from unknown sites.
  def known_source?
    return false if params[:ref].present? # the referer may be fetched too

    if params[:upload_media_asset_id].present?
      UploadMediaAsset.visible(current_user).find(params[:upload_media_asset_id].to_s).canonical_url == params[:url]
    elsif params[:post_id].present?
      post = Post.find(params[:post_id].to_s)
      post.visible?(current_user) && post.source == params[:url]
    else
      false
    end
  end
end
