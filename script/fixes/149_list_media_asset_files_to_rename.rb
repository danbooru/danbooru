#!/usr/bin/env ruby
# frozen_string_literal: true

# List the files to rename with 150_rename_media_asset_files.rb, as tab-separated old and new paths. The old paths are the
# default md5 paths, and the new ones are from `media_asset_file_path`.
#
# Every server must be storing files under the new names before running this, so the list doesn't go stale.
#
# Usage: VARIANT=full MIN_ID=1 MAX_ID=1000000 script/fixes/149_list_media_asset_files_to_rename.rb > full.tsv

require_relative "base"

types = ENV.fetch("VARIANT", MediaAsset::VARIANTS.join(",")).split(",").map(&:to_sym)
min_id = ENV.fetch("MIN_ID", 1).to_i
max_id = ENV.fetch("MAX_ID") { MediaAsset.maximum(:id) }.to_i

abort "VARIANT must be one of: #{MediaAsset::VARIANTS.join(", ")}" if (types - MediaAsset::VARIANTS).present?

MediaAsset.where(id: min_id..max_id, status: [:processing, :active, :failed]).find_each(batch_size: 10_000) do |asset|
  # Failed uploads keep their files. If the same image was uploaded again, the files belong to the newer upload.
  next if asset.failed? && MediaAsset.where(md5: asset.md5, status: [:processing, :active, :failed]).exists?(["id > ?", asset.id])

  asset.variants.select { |variant| variant.type.in?(types) }.each do |variant|
    # /original/94/43/944364e77f56183e2ebd75de757488e2.jpg
    md5 = variant.md5
    old_path = "/#{variant.type}/#{md5[0..1]}/#{md5[2..3]}/#{"sample-" if variant.type == :sample}#{md5}.#{variant.file_ext}"

    puts "#{old_path}\t#{variant.file_path}" if old_path != variant.file_path
  end
end
