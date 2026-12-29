# frozen_string_literal: true

class BackupCodesController < ApplicationController
  respond_to :text, :html, :xml, :json

  skip_before_action :redirect_if_name_invalid?, only: :index
  requires_reauthentication only: [:index, :create, :recover, :confirm_recover]
  after_action :no_store

  def index
    @user = authorize User.find(params[:user_id]), policy_class: BackupCodePolicy
    @user.generate_backup_codes!(request) if @user.backup_codes.blank?
    @continue = params[:continue].to_s.truthy?

    @backup_codes = @user.backup_codes.to_a.map { |code| code.to_s.rjust(User::BACKUP_CODE_LENGTH, "0") }

    respond_with(@user)
  end

  def create
    @user = authorize User.find(params[:user_id]), policy_class: BackupCodePolicy
    @user.generate_backup_codes!(request)

    respond_with(@user, notice: "Backup codes regenerated", location: user_backup_codes_path(@user))
  end

  def confirm_recover
    @user = authorize User.find(params[:user_id]), policy_class: BackupCodePolicy

    respond_with(@user)
  end

  def recover
    @user = authorize User.find(params[:user_id]), policy_class: BackupCodePolicy
    @user.send_backup_code!(current_user)

    respond_with(@user, notice: "Backup code sent", location: edit_admin_user_path(@user))
  end
end
