# frozen_string_literal: true

module Maintenance
  module User
    class CountFixesController < ApplicationController
      def new
        @user = authorize current_user, policy_class: CountFixPolicy
      end

      def create
        @user = authorize current_user, policy_class: CountFixPolicy
        current_user.refresh_counts!
        flash[:notice] = "Counts have been refreshed"
        redirect_to profile_path
      end
    end
  end
end
