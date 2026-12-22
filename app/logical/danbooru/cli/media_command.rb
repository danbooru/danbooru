# frozen_string_literal: true

# `bin/booructl media` commands for managing media assets.
class Danbooru::CLI::MediaCommand < Danbooru::CLI::Command
  namespace "media"

  desc "regenerate [SEARCH]", "Regenerate thumbnails, samples, metadata, and AI tags for media assets"
  long_desc <<~EOS
    Regenerate thumbnails, samples, metadata, and AI tags for all media assets matching the search, or for all media
    assets if no search is given. The search uses the same syntax as the /media_assets search, for example
    "id:1..1000 filetype:png" or "date:>2024-01-01".

    Examples:
    \x5 bin/booructl media regenerate "filetype:mp4" --no-ai-tags
    \x5 bin/booructl media regenerate --before-commit-date 2026-12-01 --no-files --no-ai-tags
    \x5 bin/booructl media regenerate --before-commit-date 2026-12-01T14:30:00Z --no-files --no-ai-tags
    \x5 bin/booructl media regenerate --after-commit-date 2026-03-02 --before-commit-date 2026-05-10 --no-files --no-ai-tags

    To get the exact timestamp for a commit hash:
    \x5 git show --no-patch --format=%cI <commit>
  EOS
  option :metadata, type: :boolean, default: true, desc: "Regenerate the dimensions, file size, and EXIF metadata"
  option :files, type: :boolean, default: true, desc: "Regenerate thumbnails and samples"
  option :ai_tags, type: :boolean, default: true, desc: "Regenerate AI tags"
  option :before_commit_date, type: :string, desc: "Only regenerate assets whose metadata was made by Danbooru code committed before this date or ISO 8601 timestamp (in UTC), or that have no commit date"
  option :after_commit_date, type: :string, desc: "Only regenerate assets whose metadata was made by Danbooru code committed on or after this date or ISO 8601 timestamp (in UTC)"
  option :dry_run, type: :boolean, default: false, desc: "List the media assets to regenerate without regenerating them"
  def regenerate(search = "")
    media_assets = MediaAssetQuery.search(search, current_user: User.system, relation: MediaAsset.active)

    committed_at = MediaMetadata.arel_table[:committed_at]

    if options[:before_commit_date].present?
      date = parse_date_option(:before_commit_date)
      media_assets = media_assets.joins(:media_metadata).where(committed_at.eq(nil).or(committed_at.lt(date)))
    end

    if options[:after_commit_date].present?
      date = parse_date_option(:after_commit_date)
      media_assets = media_assets.joins(:media_metadata).where(committed_at.gteq(date))
    end

    process_each(media_assets, "media asset") do |media_asset|
      media_asset.regenerate!(metadata: options[:metadata], files: options[:files], ai_tags: options[:ai_tags])
    end
  end

  desc "update-privacy", "Fix media assets that are private but should be public, or the reverse"
  long_desc <<~EOS
    Make the media assets of banned posts private, including the old media assets of replaced posts, and make private
    media assets public if their post isn't banned.

    This normally happens when a post is banned or unbanned. Run this to fix media assets that don't match their post.

    Private media assets that no longer have a post are left alone, because they may come from a banned post that was
    expunged.
  EOS
  option :dry_run, type: :boolean, default: false, desc: "List the media assets to update without updating them"
  def update_privacy
    Post.banned.in_batches(of: 1000) do |posts|
      old_asset_ids = PostReplacement.where(post_id: posts.ids).pluck(:old_media_asset_id)
      assets = MediaAsset.where(md5: posts.pluck(:md5)).or(MediaAsset.where(id: old_asset_ids))
      update_mismatched_assets(assets.public_only)
    end

    MediaAsset.private_only.in_batches(of: 1000) do |assets|
      update_mismatched_assets(assets)
    end
  end

  desc "update-markers [SEARCH]", "Update which images are marked as private on the image server"
  long_desc <<~EOS
    Add a marker file to the image server for all private images, then purge them from Cloudflare. If a search is given,
    update all media assets matching the search instead, and remove the markers of the ones that are public.

    This normally happens every half hour for images that changed. Run this to mark images right away, or if the markers
    were lost.

    Examples:
    \x5 bin/booructl media update-markers
    \x5 bin/booructl media update-markers "id:1234"
  EOS
  option :dry_run, type: :boolean, default: false, desc: "List the media assets to update without updating them"
  def update_markers(search = "")
    if search.present?
      media_assets = MediaAssetQuery.search(search, current_user: User.system, relation: MediaAsset.all)
    else
      media_assets = MediaAsset.active.private_only
    end

    failures = 0
    media_assets.reorder(nil).in_batches(of: PrivateImageMarker::BATCH_SIZE) do |batch|
      assets = batch.to_a
      PrivateImageMarker.update!(assets.map(&:md5).uniq) unless options[:dry_run]
      assets.each { |asset| say "media asset ##{asset.id}" }
    rescue StandardError => e
      failures += assets.size
      say_error "media assets ##{assets.first.id} to ##{assets.last.id}: #{e.class}: #{e.message}"
    end

    raise Thor::Error, "#{failures} #{"media asset".pluralize(failures)} failed" if failures > 0
  end

  private

  # @rbs assets: ActiveRecord::Relation -- The media assets to check.
  def update_mismatched_assets(assets) #: void
    assets.includes(:post, :replaced_posts).order(:id).each do |asset|
      next if asset.post.blank? && asset.replaced_posts.blank?
      next if asset.is_public? != asset.should_be_private?

      if asset.should_be_private?
        say "media asset ##{asset.id}: private"
      else
        say "media asset ##{asset.id}: public"
      end

      asset.update_privacy! unless options[:dry_run]
    end
  end

  # @rbs name: Symbol -- The name of the option, like :before_commit_date.
  # @rbs return: Time -- The parsed UTC timestamp (midnight UTC if only a date is given).
  # @raise [Thor::Error] If the option isn't a valid date or ISO 8601 timestamp.
  def parse_date_option(name)
    DateTime.iso8601(options[name]).to_time.utc
  rescue Date::Error
    raise Thor::Error, "#{options[name]} is not a valid date"
  end
end
