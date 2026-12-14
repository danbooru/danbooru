# frozen_string_literal: true

class MediaFile::Flash < MediaFile
  # XXX Some Flash files have fractional dimensions; round up to nearest integer.
  # XXX Some Flash files have negative dimensions; clamp to positive numbers.
  # XXX ExifTool can't read the dimensions of corrupt or LZMA-compressed Flash files.
  def dimensions
    return [0, 0] if metadata.width.nil? || metadata.height.nil?

    [metadata.width.ceil.clamp(1..), metadata.height.ceil.clamp(1..)]
  end
end
