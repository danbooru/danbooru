# frozen_string_literal: true

module WikiPageVersionsHelper
  def wiki_version_show_diff?(wiki_page_version)
    return false if wiki_page_version.previous.nil?

    wiki_page_version.body != wiki_page_version.previous.body || wiki_page_version.other_names_changed?
  end

  def wiki_version_other_names_diff(this_version, other_version)
    this_names = this_version.other_names
    other_names = other_version.other_names

    diff_list_html(this_names, other_names, ul_class: ["wiki-other-names-diff-list flex flex-wrap gap-1"], li_class: ["wiki-other-name chip-primary text-sm truncate"])
  end

  def wiki_version_title_diff(wiki_page_version)
    return "" if wiki_page_version.previous.nil? || wiki_page_version.title == wiki_page_version.previous.title

    name_diff = diff_name_html(wiki_page_version.title, wiki_page_version.previous.title)
    %{(<b>Rename:</b>&ensp;#{name_diff})}.html_safe
  end
end
