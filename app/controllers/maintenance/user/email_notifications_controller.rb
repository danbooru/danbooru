# frozen_string_literal: true

module Maintenance
  module User
    class EmailNotificationsController < ApplicationController
      class VerificationError < StandardError; end

      respond_to :html, :json, :xml

      before_action :validate_sig, only: [:create, :destroy]
      skip_forgery_protection only: [:create, :destroy]
      rescue_with VerificationError, status: 403

      def show
        authorize nil, policy_class: EmailNotificationPolicy
      end

      def destroy
        @user = ::User.find(params[:user_id])
        authorize @user, policy_class: EmailNotificationPolicy
        @user.update!(receive_email_notifications: false)

        # One-click unsubscribes must not be redirected (https://www.rfc-editor.org/rfc/rfc8058#section-3.1).
        if params["List-Unsubscribe"] == "One-Click"
          head 200
        else
          respond_with(@user)
        end
      end
      alias_method :create, :destroy

      private

      def validate_sig
        verifier = ActiveSupport::MessageVerifier.new(Danbooru.config.email_key, digest: "SHA256", serializer: JSON)
        calculated_sig = verifier.generate(params[:user_id].to_s)
        if !ActiveSupport::SecurityUtils.secure_compare(calculated_sig, params[:sig].to_s)
          raise VerificationError, "Invalid signature"
        end
      end
    end
  end
end
