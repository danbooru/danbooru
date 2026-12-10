# frozen_string_literal: true

module ArtistVersionsHelper
  def artist_version_other_names_diff(artist_version)
    names = artist_version.other_names
    previous_names = artist_version.previous&.other_names.to_a
    reordered = names != previous_names && names.tally == previous_names.tally
    diff_list_html(names, previous_names, show_unchanged: reordered)
  end

  def artist_version_urls_diff(artist_version)
    diff_list_html(artist_version.urls, artist_version.previous&.urls, show_unchanged: false)
  end

  def artist_version_name_diff(artist_version)
    return "" if artist_version.previous.nil? || artist_version.name == artist_version.previous.name

    name_diff = diff_name_html(artist_version.name, artist_version.previous.name)
    %{<br><br><b>Rename:</b><br>&ensp;#{name_diff}</p>}.html_safe
  end

  def artist_version_group_name_diff(artist_version)
    return "" if artist_version.group_name.to_s == artist_version.previous&.group_name.to_s

    previous_group_name = artist_version.previous.nil? ? artist_version.group_name : artist_version.previous.group_name
    group_name_diff = diff_name_html(artist_version.group_name, previous_group_name)
    %{<b>Group:</b><br>&ensp;#{group_name_diff}<br><br>}.html_safe
  end
end
