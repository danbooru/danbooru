# frozen_string_literal: true

module Admin
  class UsersController < ApplicationController
    requires_reauthentication only: [:update]
    after_action :no_store

    def edit
      @user = authorize User.find(params[:id]), :promote?
    end

    def update
      @user = authorize User.find(params[:id]), :promote?

      @level = params.expect(user: [:level]).fetch(:level).to_s

      @user.promote_to!(@level, CurrentUser.user)

      redirect_to edit_admin_user_path(@user), notice: "User updated"
    end
  end
end
