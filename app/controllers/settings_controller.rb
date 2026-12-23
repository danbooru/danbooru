# frozen_string_literal: true

# The current user's settings page, at /settings. Superadmins can view other users' settings at /users/:id/settings.
class SettingsController < ApplicationController
  respond_to :html, :xml, :json

  after_action :no_store

  def show
    @user = params[:user_id].present? ? User.find(params.expect(:user_id)) : current_user
    authorize @user, policy_class: SettingsPolicy

    if @user.is_anonymous?
      redirect_to login_path(url: helpers.current_path_with(tab: params[:tab]))
    else
      respond_with(@user)
    end
  end

  def update
    authorize current_user, policy_class: SettingsPolicy

    # Load a copy of the current user, so that if the save fails, the layout doesn't show the unsaved changes (the theme,
    # custom CSS, etc), or treat their errors as the current user's.
    @user = User.find(current_user.id)
    @user.update(permitted_attributes(@user))

    respond_with(@user, notice: "Settings updated", action: :show, location: helpers.current_path_with(tab: params[:tab]))
  end
end
