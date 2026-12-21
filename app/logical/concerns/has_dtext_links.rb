# frozen_string_literal: true

module HasDtextLinks
  extend ActiveSupport::Concern

  class_methods do
    # Declare a field that has DText links. Any wiki links or external links
    # contained in this field will be saved in the dtext_links table whenever
    # the field is updated. This allows finding wiki pages, forum posts, and
    # pool descriptions linking to a given tag.
    #
    # @rbs attribute: Symbol
    # @rbs validate: Hash[Symbol, untyped] -- Options for DtextValidator, including `max_links` and `max_forum_links`.
    #   Links over `DtextLink::MAX_LINK_LENGTH` aren't allowed if `max_links` is set, and are truncated if it isn't.
    def has_dtext_links(attribute, validate: {})
      class_attribute :dtext_links_attribute, default: attribute, instance_accessor: false

      has_many :dtext_links, as: :model, dependent: :destroy
      after_save :update_dtext_links, if: :"saved_change_to_#{attribute}?"
      validates attribute, dtext: validate, if: :"#{attribute}_changed?" if validate.present?

      # Save the links that were added to the DText, and delete the ones that were removed.
      define_method(:update_dtext_links) do
        # Saved in bulk because pages can have thousands of links. This skips callbacks, so normalize the links here.
        links = DtextLink.new_from_dtext(send("dtext_#{attribute}")).each(&:normalize_link_target).pluck(:link_type, :link_target).to_set
        old_links = DtextLink.where(model: self).pluck(:id, :link_type, :link_target)

        removed_ids = old_links.reject { |_, *link| links.include?(link) }.map(&:first)
        added_links = links - old_links.map { |_, *link| link }

        DtextLink.where(id: removed_ids).delete_all if removed_ids.present?
        DtextLink.insert_all!(added_links.map { |link_type, link_target| { model_type: self.class.name, model_id: id, link_type:, link_target: } }) if added_links.present? # rubocop:disable Rails/SkipsModelValidations
        dtext_links.reset
      end

      # Whether the saved links differ from the links in the DText, e.g. because the way links are parsed has changed.
      # Call `update_dtext_links` to fix them.
      define_method(:stale_dtext_links?) do
        links = DtextLink.new_from_dtext(send("dtext_#{attribute}")).each(&:normalize_link_target)
        links.pluck(:link_type, :link_target).to_set != dtext_links.pluck(:link_type, :link_target).to_set
      end
    end

    # Return pages (e.g. wikis, forum posts, pool descriptions) that link to the given wiki page.
    def linked_to(title)
      where(dtext_links: DtextLink.where(model_type: name).wiki_link.where(link_target: WikiPage.normalize_title(title)))
    end

    # Return pages that don't link to the given wiki page.
    def not_linked_to(title)
      where.not(dtext_links: DtextLink.where(model_type: name).wiki_link.where(link_target: WikiPage.normalize_title(title)))
    end
  end
end
