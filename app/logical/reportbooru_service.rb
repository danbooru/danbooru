# frozen_string_literal: true

# An API client for the Reportbooru service. Reportbooru tracks post view
# counts, post search counts, and missed search counts.
#
# @see https://github.com/r888888888/reportbooru
class ReportbooruService
  attr_reader :http, :reportbooru_server

  def initialize(http: Danbooru::Http.internal, reportbooru_server: Danbooru.config.reportbooru_server)
    @reportbooru_server = reportbooru_server
    @http = http.timeout(1)
  end

  # Reportbooru counts each day in the site's time zone, not the user's.
  #
  # @rbs return: Date -- the current date in the site's time zone
  def self.current_date
    Time.zone_default.today
  end

  # True if Reportbooru is configured.
  def enabled? #: bool
    reportbooru_server.present?
  end

  # Get the list of today's top missed searches.
  # @rbs expires_in: ActiveSupport::Duration | Integer -- the length of time to cache the results
  # @rbs return: Array[[String, Integer]] -- a list of searches and their search counts
  def missed_search_rankings(expires_in: 1.minute)
    return [] unless enabled?

    response = http.cache(expires_in).get("#{reportbooru_server}/missed_searches")
    return [] if response.status != 200

    body = response.to_s.force_encoding("utf-8")
    body.lines.map(&:split).map { [_1, _2.to_i] }
  end

  # Get the list of the day's top searches.
  # @rbs date: Date -- the date to check (YYYY-MM-DD)
  # @rbs expires_in: ActiveSupport::Duration | Integer -- the length of time to cache the results
  # @rbs return: Array[[String, Float]] -- a list of searches and their search counts
  def post_search_rankings(date, expires_in: 1.minute)
    request("#{reportbooru_server}/post_searches/rank?date=#{date}", expires_in)
  end

  # Get the list of the day's most viewed posts.
  # @rbs date: Date -- the date to check (YYYY-MM-DD)
  # @rbs expires_in: ActiveSupport::Duration | Integer -- the length of time to cache the results
  # @rbs return: Array[[String, Float]] -- a map from post ids to view counts
  def post_view_rankings(date, expires_in: 1.minute)
    request("#{reportbooru_server}/post_views/rank?date=#{date}", expires_in)
  end

  def popular_searches(date, limit: 100, expires_in: 5.minutes)
    ranking = post_search_rankings(date, expires_in: expires_in)
    ranking = post_search_rankings(date.yesterday, expires_in: expires_in) if ranking.blank?
    ranking.take(limit).map(&:first)
  end

  def popular_posts(date, limit: 100)
    ranking = post_view_rankings(date)
    ranking = post_view_rankings(date.yesterday) if ranking.blank?
    post_ids = ranking.take(limit).map { |x| x[0].to_i }
    posts = Post.includes(:media_asset).where(id: post_ids).index_by(&:id)
    post_ids.filter_map { posts[it] }
  end

  # Send a request to Reportbooru
  # @rbs url: String -- the full Reportbooru URL
  # @rbs expires_in: ActiveSupport::Duration | Integer -- the length of time to cache the results
  # @rbs return: Array[untyped] -- the parsed JSON response, or an empty array on failure
  def request(url, expires_in)
    return [] unless enabled?

    response = http.cache(expires_in, race_condition_ttl: 10.seconds).get(url)
    return [] if response.status != 200

    json = response.to_s.force_encoding("utf-8").parse_json
    json.is_a?(Array) ? json : []
  end
end
