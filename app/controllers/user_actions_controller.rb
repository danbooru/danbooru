# frozen_string_literal: true

class UserActionsController < ApplicationController
  requires_reauthentication only: [:index]
  respond_to :html, :xml, :json

  def index
    if params[:user_id]
      @user = User.find(params.expect(:user_id))
    elsif (user_id = search_param(:user_id))
      @user = User.find_by(id: user_id)
    elsif (user_name = search_param(:user_name))
      @user = User.find_by_name(user_name)
    end

    @user_actions = authorize UserAction.for_user(current_user).paginated_search(params, max_limit: 100, defaults: { user_id: @user&.id }, count_pages: @user.present?)
    if request.format.html?
      @user_actions = @user_actions.includes(:user, model: [:artist, :post, :note, :user, :creator, :banner, :bulk_update_request, :tag, :antecedent_tag, :consequent_tag, :topic, :purchaser, :recipient, :to, :forum_topic, { model: [:creator, :from], forum_post: [:topic], comment: [:creator, :post] }])
      @dtext_references = DText.preprocess(@user_actions.filter_map(&:dtext))
    end

    respond_with(@user_actions)
  end
end
