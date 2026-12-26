# frozen_string_literal: true

module Moderator
  module Post
    class PostsController < ApplicationController
      respond_to :html, :json, :xml, :js

      def expunge
        @post = authorize ::Post.find(params[:id])
        @post.expunge_later!(current_user)

        respond_with(@post, notice: "Post is queued for permanent deletion")
      end

      def ban
        @post = authorize ::Post.find(params[:id])
        @post.ban!(current_user)

        respond_with(@post, notice: "Post was banned")
      end

      def unban
        @post = authorize ::Post.find(params[:id])
        @post.unban!(current_user)

        respond_with(@post, notice: "Post was unbanned")
      end
    end
  end
end
