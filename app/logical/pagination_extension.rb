# frozen_string_literal: true

# A mixin that adds a `#paginate` method to an ActiveRecord relation.
#
# There are two pagination techniques. The first is page-based (numbered):
#
#   https://danbooru.donmai.us/posts?page=1
#   https://danbooru.donmai.us/posts?page=2
#   https://danbooru.donmai.us/posts?page=3
#
# The second is id-based (sequential):
#
#   https://danbooru.donmai.us/posts?page=a1000&limit=100
#   https://danbooru.donmai.us/posts?page=a1100&limit=100
#   https://danbooru.donmai.us/posts?page=a1200&limit=100
#
#   https://danbooru.donmai.us/posts?page=b1000&limit=100
#   https://danbooru.donmai.us/posts?page=b900&limit=100
#   https://danbooru.donmai.us/posts?page=b800&limit=100
#
# where a1000 means "after id 1000" and b1000 means "before id 1000".
#
module PaginationExtension
  class PaginationError < StandardError; end

  attr_accessor :current_page, :records_per_page, :paginator_count, :paginator_mode, :paginator_page_limit, :paginator_cap_count

  # Paginate an ActiveRecord relation. Returns a relation for the given page and number of posts per page.
  #
  # @rbs page: String -- the page number, or an "aNNN" or "bNNN" string
  # @rbs limit: Integer? -- the number of posts per page
  # @rbs max_limit: Integer -- the maximum number of posts per page the user can view
  # @rbs page_limit: Integer -- the highest page the user can view
  # @rbs count: Integer? -- the precalculated number of search results, or nil to calculate it
  # @rbs search_count: untyped -- if truthy, don't calculate the number of results; assume a large number of results
  # @rbs cap_count: Integer? -- the most results to count. If there are more, assume a large number of results. Defaults to
  #   20,000, or the number of results the user can page through if it's lower.
  def paginate(page, limit: nil, max_limit: 1000, page_limit: CurrentUser.user.page_limit, count: nil, search_count: nil, cap_count: nil) # rubocop:disable Metrics/ParameterLists
    @records_per_page = limit.presence || Danbooru.config.posts_per_page
    @records_per_page = @records_per_page.to_i.clamp(1, max_limit)
    @paginator_page_limit = page_limit
    # Higher caps can be slower than counting everything, because Postgres picks plans that are slow for many rows when it
    # expects to stop early.
    @paginator_cap_count = cap_count || [page_limit * records_per_page, 20_000].min

    if count.present?
      @paginator_count = count
    elsif !search_count.nil? && search_count.blank?
      @paginator_count = Float::INFINITY
    end

    if page.to_s.match?(/\A[ab]\d+\z/i) && column_names.exclude?("id")
      raise PaginationError, "You can't use page=#{page.to_s.first} on this page."
    elsif page.to_s =~ /\Ab(\d+)\z/i
      @paginator_mode = :sequential_before
      paginate_sequential_before($1, records_per_page)
    elsif page.to_s =~ /\Aa(\d+)\z/i
      @paginator_mode = :sequential_after
      paginate_sequential_after($1, records_per_page)
    elsif page.to_i > page_limit
      raise PaginationError, "You cannot go beyond page #{page_limit}."
    else
      @paginator_mode = :numbered
      @current_page = [page.to_i, 1].max

      paginate_numbered(current_page, records_per_page)
    end
  end

  def paginate_sequential_before(before_id, limit)
    where(id: ...before_id.to_i).reorder("#{table_name}.id DESC").limit(limit + 1)
  end

  def paginate_sequential_after(after_id, limit)
    where(id: (after_id.to_i + 1)..).reorder("#{table_name}.id ASC").limit(limit + 1)
  end

  def paginate_numbered(page, limit)
    offset((page - 1) * limit).limit(limit)
  end

  def is_first_page?
    case paginator_mode
    when :numbered
      current_page == 1
    when :sequential_before
      false
    when :sequential_after
      load
      @records.size <= records_per_page
    end
  end

  def is_last_page?
    case paginator_mode
    when :numbered
      current_page >= total_pages
    when :sequential_before
      load
      @records.size <= records_per_page
    when :sequential_after
      false
    end
  end

  def prev_page
    if is_first_page?
      nil
    elsif paginator_mode == :numbered
      current_page - 1
    elsif records.present?
      "a#{records.first.id}"
    else
      nil
    end
  rescue ActiveRecord::QueryCanceled
    nil
  end

  def next_page
    if is_last_page?
      nil
    elsif paginator_mode == :numbered && current_page < paginator_page_limit
      current_page + 1
    elsif records.present?
      "b#{records.last.id}"
    else
      nil
    end
  rescue ActiveRecord::QueryCanceled
    nil
  end

  # XXX Hack: in sequential pagination we fetch one more record than we
  # need so that we can tell when we're on the first or last page. Here
  # we override a rails internal method to discard that extra record. See
  # #2044, #3642.
  def records
    case paginator_mode
    when :sequential_before
      super.first(records_per_page)
    when :sequential_after
      super.first(records_per_page).reverse
    when :numbered
      super
    end
  end

  # Return the number of pages of results, or infinity if there are too many results or it takes too long to count them.
  # If the results weren't counted, but the current page isn't full, then it's the last page.
  def total_pages
    if total_count.finite?
      (total_count.to_f / records_per_page).ceil
    elsif paginator_mode == :numbered && records.size < records_per_page
      current_page
    else
      Float::INFINITY
    end
  end

  # Return the number of results, or infinity if there are more than the capped count, or it takes too long to count them.
  def total_count
    self.paginator_count ||= begin
      results = except(:offset, :order).reorder(nil).limit(paginator_cap_count + 1)
      count = klass.with_timeout(1_000, Float::INFINITY) { unscoped.from(results).count }
      (count > paginator_cap_count) ? Float::INFINITY : count
    end
  end
end
