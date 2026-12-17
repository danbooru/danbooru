#!/usr/bin/env ruby
# frozen_string_literal: true

# Regenerate media asset file keys in batches to avoid table bloat.

require_relative "base"

PASSES = 10
BATCH_SIZE = 10_000

fix = ENV.fetch("FIX", "false").truthy?
min_id = ENV.fetch("MIN_ID", 1).to_i
max_id = ENV.fetch("MAX_ID") { MediaAsset.maximum(:id) }.to_i
delay = ENV.fetch("SLEEP", 0.05).to_f

old_assets = MediaAsset.where(id: min_id..max_id).where("length(media_assets.file_key) != ?", MediaAsset::FILE_KEY_LENGTH)

if !fix
  puts "#{old_assets.count} assets have old keys. Run with FIX=true to update them."
  exit
end

abort "Drop the index on file_key first." if MediaAsset.connection.index_exists?(:media_assets, :file_key)

PASSES.times do |pass|
  started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  updated = 0

  (min_id..max_id).step(BATCH_SIZE) do |first_id|
    last_id = [first_id + BATCH_SIZE - 1, max_id].min

    MediaAsset.transaction do
      ids = old_assets.where(id: first_id..last_id).where("media_assets.id % ? = ?", PASSES, pass).order(:id).lock("FOR NO KEY UPDATE SKIP LOCKED").pluck(:id)
      next if ids.empty?

      keys = ids.map { MediaAsset.generate_file_key }
      updated += MediaAsset.connection.update(MediaAsset.sanitize_sql([<<~SQL.squish, ids, keys]))
        UPDATE media_assets
        SET file_key = new_keys.file_key
        FROM unnest(ARRAY[?], ARRAY[?]) AS new_keys (id, file_key)
        WHERE media_assets.id = new_keys.id
      SQL
    end

    puts "pass=#{pass + 1}/#{PASSES} id=#{last_id}/#{max_id} updated=#{updated}" if (first_id - min_id) % (BATCH_SIZE * 100) == 0
    sleep delay
  end

  seconds = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
  puts "Finished pass #{pass + 1}/#{PASSES}: updated #{updated} assets in #{seconds.round} seconds"
end

puts "#{old_assets.unscope(where: :id).count} assets still have old keys. Rerun the script if this isn't 0."
