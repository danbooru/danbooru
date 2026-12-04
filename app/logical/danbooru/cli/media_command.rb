# frozen_string_literal: true

# `bin/booructl media` commands for regenerating media assets.
class Danbooru::CLI::MediaCommand < Danbooru::CLI::Command
  namespace "media"

  desc "regenerate [SEARCH]", "Regenerate thumbnails, samples, metadata, and AI tags for media assets"
  long_desc <<~EOS
    Regenerate thumbnails, samples, metadata, and AI tags for all media assets matching the search, or for all media
    assets if no search is given. The search uses the same syntax as the /media_assets search, for example
    "id:1..1000 filetype:png" or "date:>2024-01-01".

    Examples:

      bin/booructl media regenerate "filetype:mp4" --no-ai-tags
      bin/booructl media regenerate --before-commit-date 2026-12-01 --no-files --no-ai-tags
      bin/booructl media regenerate --after-commit-date 2026-03-02 --before-commit-date 2026-05-10 --no-files --no-ai-tags
  EOS
  option :metadata, type: :boolean, default: true, desc: "Regenerate the dimensions, file size, and EXIF metadata"
  option :files, type: :boolean, default: true, desc: "Regenerate thumbnails and samples"
  option :ai_tags, type: :boolean, default: true, desc: "Regenerate AI tags"
  option :before_commit_date, type: :string, desc: "Only regenerate assets whose metadata was made by Danbooru code committed before this date (YYYY-MM-DD, in UTC), or that have no commit date"
  option :after_commit_date, type: :string, desc: "Only regenerate assets whose metadata was made by Danbooru code committed on or after this date (YYYY-MM-DD, in UTC)"
  option :dry_run, type: :boolean, default: false, desc: "List the media assets to regenerate without regenerating them"
  def regenerate(search = "")
    media_assets = MediaAssetQuery.search(search, current_user: User.system, relation: MediaAsset.active)

    commit_date = Arel::Nodes::InfixOperation.new("->>", MediaMetadata.arel_table[:metadata], Arel::Nodes.build_quoted("Danbooru:CommitDate"))

    if options[:before_commit_date].present?
      date = parse_date_option(:before_commit_date)
      media_assets = media_assets.joins(:media_metadata).where(commit_date.eq(nil).or(commit_date.lt(date.iso8601)))
    end

    if options[:after_commit_date].present?
      date = parse_date_option(:after_commit_date)
      media_assets = media_assets.joins(:media_metadata).where(commit_date.gteq(date.iso8601))
    end

    process_each(media_assets, "media asset") do |media_asset|
      media_asset.regenerate!(metadata: options[:metadata], files: options[:files], ai_tags: options[:ai_tags])
    end
  end

  private

  # @param name [Symbol] The name of the option, like :before_commit_date.
  # @return [Date] The date given in the option.
  # @raise [Thor::Error] If the option isn't a valid date.
  def parse_date_option(name)
    options[name].parse_date!
  rescue Date::Error => e
    raise Thor::Error, e.message
  end
end
