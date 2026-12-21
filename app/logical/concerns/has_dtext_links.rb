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
      before_save :update_dtext_links, if: :dtext_links_changed?
      validates attribute, dtext: validate, if: :"#{attribute}_changed?" if validate.present?

      define_method(:dtext_links_changed?) do
        new_dtext = send("dtext_#{attribute}")     # new_dtext = dtext_body
        old_dtext = send("dtext_#{attribute}_was") # old_dtext = dtext_body_was

        attribute_changed?(attribute) && old_dtext.links_differ?(new_dtext)
      end

      define_method(:update_dtext_links) do
        dtext = send("dtext_#{attribute}")
        self.dtext_links = DtextLink.new_from_dtext(dtext)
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
