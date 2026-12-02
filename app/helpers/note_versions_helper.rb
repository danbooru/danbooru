# frozen_string_literal: true

module NoteVersionsHelper
  def note_version_position_diff(note_version)
    position = "#{note_version.x},#{note_version.y}"
    return position if note_version.previous.nil? || !note_version.was_moved?

    "#{note_version.previous.x},#{note_version.previous.y} -> #{position}"
  end

  def note_version_size_diff(note_version)
    size = "#{note_version.width}x#{note_version.height}"
    return size if note_version.previous.nil? || !note_version.was_resized?

    "#{note_version.previous.width}x#{note_version.previous.height} -> #{size}"
  end
end
