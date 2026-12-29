# frozen_string_literal: true

class PasswordsController < ApplicationController
  respond_to :html, :xml, :json
  after_action :no_store

  def edit
    @user = authorize user, policy_class: PasswordPolicy

    if @user.is_anonymous?
      redirect_to login_path(url: edit_password_path)
    else
      respond_with(@user)
    end
  end

  def update
    @user = authorize user, policy_class: PasswordPolicy

    success = @user.change_password(
      current_password: user_params[:current_password],
      new_password: user_params[:password],
      password_confirmation: user_params[:password_confirmation],
      verification_code: user_params[:verification_code],
      request: request,
    )

    if success
      session.delete(:insecure_password)
      notice = "Password updated"
    end

    respond_with(@user, notice: notice)
  end

  private

  def user
    if params[:user_id].present?
      User.find(params.expect(:user_id))
    else
      current_user
    end
  end

  def user_params
    pundit_params_for(User)
  end
end
