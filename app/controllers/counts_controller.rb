# frozen_string_literal: true

class CountsController < ApplicationController
  respond_to :html, :xml, :json

  def posts
    raise ActionController::BadRequest, "tags parameter must be a string" unless params[:tags].nil? || params[:tags].is_a?(String)

    post_query = PostQuery.normalize(params[:tags], current_user: current_user, tag_limit: current_user.tag_query_limit)
    authorize post_query, policy_class: PostQueryPolicy
    post_query.validate_tag_limit!

    can_use_exact_counts = policy(post_query).can_use_exact_counts?
    estimate_count = params[:estimate_count] if params[:estimate_count].is_a?(String)
    estimate_count = !can_use_exact_counts || (estimate_count || "true").truthy?
    skip_cache = can_use_exact_counts && params[:skip_cache].to_s.truthy?
    @count = post_query.fast_count(timeout: current_user.statement_timeout, estimate_count: estimate_count, skip_cache: skip_cache)

    if request.format.xml?
      respond_with({ posts: @count }, root: "counts")
    else
      respond_with({ counts: { posts: @count }})
    end
  end
end
