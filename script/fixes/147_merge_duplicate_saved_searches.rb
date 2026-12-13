#!/usr/bin/env ruby
# frozen_string_literal: true

# Merge saved searches where the same user saved the same query more than once. Keeps the oldest search, adds the labels
# from the others to it, and deletes the others. Must be run before the unique index on (user_id, query) is added.
#
# Old queries are renormalized first, so they match new searches for the same query. In a dry run, the merges don't
# include searches that only become duplicates after renormalizing.

require_relative "base"

fix = ENV.fetch("FIX", "false").truthy?

SavedSearch.find_each do |saved_search|
  query = SavedSearch.normalize_query(saved_search.query)
  next if query == saved_search.query

  puts({ id: saved_search.id, old_query: saved_search.query, new_query: query }.to_json)

  # Only update the query if it hasn't changed since it was loaded.
  SavedSearch.where(id: saved_search.id).where("saved_searches.query = ?", saved_search.query).update_all(query: query, updated_at: Time.zone.now) if fix # rubocop:disable Rails/WhereEquals, Rails/SkipsModelValidations
rescue PostQuery::Error, ActiveRecord::StatementInvalid => e
  puts({ id: saved_search.id, query: saved_search.query, error: e.message }.to_json)
end

duplicates = SavedSearch.group(:user_id, :query).having("COUNT(*) > 1").pluck(:user_id, :query)

duplicates.each do |user_id, query|
  SavedSearch.transaction do
    # Compare the raw query, not a normalized one, because that's what the unique index is on.
    saved_searches = SavedSearch.where(user_id: user_id).where("saved_searches.query = ?", query).order(:id).lock.to_a # rubocop:disable Rails/WhereEquals
    next if saved_searches.size <= 1

    kept, *removed = saved_searches
    labels = saved_searches.flat_map(&:labels).uniq

    puts({ user_id: user_id, query: query, kept_id: kept.id, removed_ids: removed.map(&:id), labels: labels }.to_json)

    if fix
      # Skip validations, because the merged labels may go over the label limit.
      kept.update_columns(labels: labels, updated_at: Time.zone.now) # rubocop:disable Rails/SkipsModelValidations
      SavedSearch.where(id: removed.map(&:id)).delete_all
    end
  end
end
