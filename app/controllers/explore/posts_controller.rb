# frozen_string_literal: true

module Explore
  class PostsController < ApplicationController
    respond_to :html, :xml, :json

    def popular
      @date, @scale, @min_date, @max_date = parse_date(params)

      @posts = popular_posts(@min_date, @max_date).paginate(params[:page], limit: per_page, search_count: false)
      authorize @posts, policy_class: ExplorePostPolicy

      respond_with(@posts)
    end

    def viewed
      @date, @scale, @min_date, @max_date = parse_date(params, default: ReportbooruService.current_date)
      @posts = ReportbooruService.new.popular_posts(@date)
      authorize @posts, policy_class: ExplorePostPolicy

      respond_with(@posts)
    end

    def searches
      @date, @scale, @min_date, @max_date = parse_date(params, default: ReportbooruService.current_date)
      @searches = ReportbooruService.new.post_search_rankings(@date)
      authorize @searches, policy_class: ExplorePostPolicy

      respond_with(@searches)
    end

    def missed_searches
      @missed_searches = ReportbooruService.new.missed_search_rankings
      authorize @missed_searches, policy_class: ExplorePostPolicy

      respond_with(@missed_searches)
    end

    private

    def parse_date(params, default: Time.zone.today)
      date = params[:date].present? ? params[:date].to_s.parse_date! : default
      scale = params[:scale].in?(["day", "week", "month"]) ? params[:scale] : "day"
      min_date = date.send("beginning_of_#{scale}")
      max_date = date.send("next_#{scale}").send("beginning_of_#{scale}")

      [date, scale, min_date, max_date]
    end

    def popular_posts(min_date, max_date)
      Post.where(created_at: min_date.beginning_of_day...max_date.beginning_of_day).includes(:media_asset).user_tag_match("order:score")
    end
  end
end
