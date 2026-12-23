# frozen_string_literal: true

# `bin/booructl dtext` commands for managing the DText in forum posts, wiki pages, comments, etc.
class Danbooru::CLI::DtextCommand < Danbooru::CLI::Command
  namespace "dtext"

  # The values of the --type option.
  TYPES = {
    "forum" => "ForumPost",
    "wiki" => "WikiPage",
    "pool" => "Pool",
    "comment" => "Comment",
    "dmail" => "Dmail",
    "wiki-version" => "WikiPageVersion",
  }

  desc "reindex [TEXT]", "Rebuild the links saved for forum posts, wiki pages, comments, etc."
  long_desc <<~EOS
    Update the links saved for forum posts, wiki pages, pools, comments, dmails, and old versions of wiki pages. Run
    this after changing how links are parsed, like after adding a domain to `alternate_domains` in the config.

    Only records whose links are out of date are updated and listed. If TEXT is given, only records containing it are
    checked.

    Example: bin/booructl dtext reindex safebooru.donmai.us --type forum
  EOS
  option :type, type: :string, default: "all", enum: ["all", *TYPES.keys], desc: "The records to reindex"
  option :dry_run, type: :boolean, default: false, desc: "List the records to reindex without reindexing them"
  def reindex(text = nil)
    models = (options[:type] == "all") ? TYPES.values : [TYPES[options[:type]]]
    errors = models.filter_map { |model| reindex_each(model.constantize, text) }

    raise Thor::Error, errors.join(", ") if errors.any?
  end

  private

  # Rebuild the links of the records of one model whose links are out of date.
  #
  # @rbs return: String? -- The error message, if any records failed.
  def reindex_each(model, text)
    relation = model.includes(:dtext_links)
    relation = relation.where_ilike(model.dtext_links_attribute, "*#{text.escape_wildcards}*") if text.present?

    process_each(relation, model.model_name.human.downcase, filter: :stale_dtext_links?.to_proc) do |record|
      # Reload the record in case it was edited or deleted after its batch was loaded.
      record.with_lock { record.update_dtext_links }
    end

    nil
  rescue Thor::Error => e
    e.message
  end
end
