# frozen_string_literal: true

class StaticController < ApplicationController
  respond_to :html, :json, :xml
  skip_forgery_protection only: :not_found, if: -> { request.format.js? }

  # The opensearch file is cached and the same for every user.
  anonymous_only only: :opensearch
  after_action :skip_authorization

  def privacy_policy
  end

  def terms_of_service
  end

  def not_found
    if request.format.html? && Danbooru.config.page_not_found_pool_id.present?
      @pool = Pool.find(Danbooru.config.page_not_found_pool_id)
      @post = @pool.posts.sample
      @artist = @post.tags.find(&:artist?) if @post.present?
    end

    render_error_page(404, nil, template: "static/not_found", message: "Page not found")
  end

  def dtext_help
    redirect_to wiki_page_path("help:dtext") unless request.format.js?
  end

  def colors
  end

  def components
  end

  def opensearch
    expires_in 1.day, public: true
  end

  def site_map
  end

  def csp_test
  end

  def sitemap_index
    @sitemap = params[:sitemap]
    @limit = 1000

    case @sitemap
    when "artists"
      @relation = Artist.undeleted
      @search = { is_deleted: "false" }
    when "forum_topics"
      @relation = ForumTopic.undeleted
      @search = { is_deleted: "false" }
    when "pools"
      @relation = Pool.undeleted
      @search = { is_deleted: "false" }
    when "posts"
      @relation = Post.order(id: :asc)
      @search = {} #: Hash[Symbol, String]
    when "tags"
      @relation = Tag.nonempty
      @search = {} #: Hash[Symbol, String]
    when "users"
      @relation = User.all
      @search = {} #: Hash[Symbol, String]
    when "wiki_pages"
      @relation = WikiPage.undeleted
      @search = { is_deleted: "false" }
    else
      raise ActiveRecord::RecordNotFound, "Sitemap not found"
    end
  end
end
