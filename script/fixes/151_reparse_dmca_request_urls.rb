#!/usr/bin/env ruby
# frozen_string_literal: true

# Add missing URLs and posts to old DMCA requests. Run this after adding a domain to
# `Danbooru.config.alternate_domains`, because links to that domain were ignored before.
#
# This only adds URLs and posts. It never removes ones that are already saved.
#
# Usage: FIX=true script/fixes/151_reparse_dmca_request_urls.rb

require_relative "base"

fix = ENV.fetch("FIX", "false").truthy?

DmcaRequest.find_each do |dmca|
  old_urls = dmca.danbooru_urls
  old_post_ids = dmca.post_ids

  dmca.send(:parse_danbooru_urls)
  dmca.danbooru_urls = old_urls | dmca.danbooru_urls
  dmca.post_ids = (old_post_ids | dmca.post_ids).sort
  next unless dmca.changed?

  puts({
    id: dmca.id,
    added_urls: dmca.danbooru_urls - old_urls,
    added_post_ids: dmca.post_ids - old_post_ids,
  }.to_json)

  dmca.save! if fix
end
