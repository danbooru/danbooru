#!/usr/bin/env ruby
# frozen_string_literal: true

# Fix pool versions that have the pool's creation date as their `created_at`, by setting it to the time of the edit
# (`updated_at`). For versions merged from several edits, this is the time of the last edit.
#
# Usage: script/fixes/152_fix_pool_version_created_at.rb (dry run), or FIX=true script/fixes/152_fix_pool_version_created_at.rb

require_relative "base"

fix = ENV.fetch("FIX", "false").truthy?

# Old versions saved `created_at` without fractions of a second, so it only matches the pool's to the second.
versions = PoolVersion.joins(:pool).where("date_trunc('second', pool_versions.created_at) = date_trunc('second', pools.created_at) AND pool_versions.updated_at != pool_versions.created_at")
puts "#{versions.count} pool versions to fix"

if fix
  versions.in_batches.update_all("created_at = pool_versions.updated_at") # rubocop:disable Rails/SkipsModelValidations
end
