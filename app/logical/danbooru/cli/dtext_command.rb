# frozen_string_literal: true

# `bin/booructl dtext` commands for managing the DText in forum posts, wiki pages, and pools.
class Danbooru::CLI::DtextCommand < Danbooru::CLI::Command
  namespace "dtext"

  desc "reindex [TEXT]", "Rebuild the links saved for forum posts, wiki pages, and pools"
  long_desc <<~EOS
    Update the links listed at /dtext_links for forum posts, wiki pages, and pools. Run this after changing how links
    are parsed, like after adding a domain to `alternate_domains` in the config.

    If TEXT is given, only records containing it are updated.

    Example: bin/booructl dtext reindex safebooru.donmai.us --type forum
  EOS
  option :type, type: :string, default: "all", enum: %w[all forum wiki pool], desc: "The records to reindex"
  option :dry_run, type: :boolean, default: false, desc: "List the records to reindex without reindexing them"
  def reindex(text = nil)
    errors = [] #: Array[String?]
    errors << reindex_each(ForumPost, :body, "forum post", text, &:dtext_body) if options[:type].in?(%w[all forum])
    errors << reindex_each(WikiPage, :body, "wiki page", text, &:dtext_body) if options[:type].in?(%w[all wiki])
    errors << reindex_each(Pool, :description, "pool", text, &:dtext_description) if options[:type].in?(%w[all pool])

    raise Thor::Error, errors.compact.join(", ") if errors.any?
  end

  private

  # Rebuild the links of every record of one model. Records whose links are the same are left alone.
  #
  # @rbs &: (untyped record) -> DText -- The record's DText.
  # @rbs return: String? -- The error message, if any records failed.
  def reindex_each(model, attribute, name, text)
    relation = model.includes(:dtext_links)
    relation = relation.where_ilike(attribute, "*#{text.escape_wildcards}*") if text.present?

    process_each(relation, name) do |record|
      links = DtextLink.new_from_dtext(yield(record)).each(&:normalize_link_target)
      new_links = links.to_set { |link| [link.link_type, link.link_target] }
      old_links = record.dtext_links.to_set { |link| [link.link_type, link.link_target] }

      record.dtext_links = links if new_links != old_links
    end

    nil
  rescue Thor::Error => e
    e.message
  end
end
