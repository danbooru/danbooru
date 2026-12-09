module MediaFileTestHelper
  # Test thumbnail generation: assert that the preview generated for every file in test/files/<file_type> stays the
  # same across dependency updates, or nil for files that are expected to fail to generate a preview at all.
  #
  # This helps us discover changes to thumbnail generation early.
  #
  # `hashes` must cover every file in test/files/<file_type>; this is checked so that new fixture files don't
  # silently go untested. If a file is missing, the failure message prints a ready-to-paste line for it.
  #
  # @param file_type [String] the directory under test/files/ to glob (e.g. "png", "mp4")
  # @param format [Symbol] :jpeg to test 150x150 JPEG previews, or :webp to test 720x720 WebP previews. These use
  #   different encoders, with the same settings as the thumbnails in `MediaAsset::Variant#convert_file`.
  # @param hashes [Hash<String, Array<(Integer, Integer, String)>, nil>] a map of file name to [width, height,
  #   pixel hash], or nil if the file is expected to fail to generate a preview
  def should_generate_previews(file_type, format: :jpeg, **hashes)
    max_width, max_height, options = case format
    in :jpeg then [150, 150, { format: :jpeg, quality: 85 }]
    in :webp then [720, 720, { format: :webp, quality: 75 }]
    end

    call_location = caller_locations.find { |loc| loc.path.end_with?("_test.rb") }&.to_s || caller_locations(1, 1).first.to_s

    file_names = Dir.glob("test/files/#{file_type}/*.*").reject { |name| name.end_with?(".md", ".json") }

    missing_file_names = file_names - hashes.keys
    if missing_file_names.any?
      lines = missing_file_names.map { |file_name| "        #{preview_hash_line(file_name, max_width, max_height, **options)}" }
      flunk("test/files/#{file_type} has untested files; add these lines to the thumbnail test:\n#{lines.join("\n")}\nDefined at: #{call_location}")
    end

    extra_file_names = hashes.keys - file_names
    assert_empty(extra_file_names, "hashes has entries for files that no longer exist: #{extra_file_names}\nDefined at: #{call_location}")

    hashes.each do |file_name, expected|
      preview = generate_preview(file_name, max_width, max_height, **options)

      if expected.nil?
        assert_nil(preview, "On file: #{file_name}\nDefined at: #{call_location}")
      else
        width, height, hash = expected
        assert_equal([width, height], preview&.dimensions, "On file: #{file_name}\nDefined at: #{call_location}")
        assert_equal(hash, preview&.pixel_hash, "On file: #{file_name}\nDefined at: #{call_location}")
      end
    rescue Minitest::Assertion => e
      raise e.exception("On file: #{file_name}\nDefined at: #{call_location}\n#{e.message}")
    ensure
      preview&.close
    end
  end

  # Assert that the pixel hash of every file in test/files/<file_type> stays the same across dependency updates. A
  # changed pixel hash means existing posts' pixel hashes no longer match new uploads of the same image. Animated and
  # undecodable files use the file's MD5 instead.
  #
  # Like `should_generate_previews`, `hashes` must cover every file, and missing files are printed as lines to paste.
  #
  # @param file_type [String] the directory under test/files/ to glob (e.g. "png", "jpg")
  # @param hashes [Hash<String, String>] a map of file name to pixel hash
  def should_have_pixel_hashes(file_type, **hashes)
    call_location = caller_locations.find { |loc| loc.path.end_with?("_test.rb") }&.to_s || caller_locations(1, 1).first.to_s
    file_names = Dir.glob("test/files/#{file_type}/*.*").reject { |name| name.end_with?(".md", ".json") }.sort

    missing_file_names = file_names - hashes.keys
    if missing_file_names.any?
      lines = missing_file_names.map { |file_name| "        #{file_name.inspect} => #{MediaFile.open(file_name, &:pixel_hash).inspect}," }
      flunk("test/files/#{file_type} has untested files; add these lines to the pixel hash test:\n#{lines.join("\n")}\nDefined at: #{call_location}")
    end

    extra_file_names = hashes.keys - file_names
    assert_empty(extra_file_names, "hashes has entries for files that no longer exist: #{extra_file_names}\nDefined at: #{call_location}")

    hashes.each do |file_name, hash|
      assert_equal(hash, MediaFile.open(file_name, &:pixel_hash), "On file: #{file_name}\nDefined at: #{call_location}")
    end
  end

  # @return [MediaFile, nil] the preview of the file, or nil if generating a preview isn't supported or fails
  def generate_preview(file_name, max_width, max_height, **options)
    MediaFile.open(file_name) do |file|
      file.preview(max_width, max_height, **options)
    rescue NotImplementedError
      nil
    end
  end

  # @return [String] a hash literal line (e.g. `"test/files/png/foo.png" => [16, 16, "abc123"],`) suitable for
  #   pasting directly into a `should_generate_previews` call, describing the current preview for the file
  def preview_hash_line(file_name, max_width, max_height, **options)
    preview = generate_preview(file_name, max_width, max_height, **options)

    if preview.nil?
      "#{file_name.inspect} => nil,"
    else
      width, height = preview.dimensions
      hash = preview.pixel_hash
      preview.close
      "#{file_name.inspect} => [#{width}, #{height}, #{hash.inspect}],"
    end
  end

  # Write an uncompressed zip by hand, so the headers can be inconsistent in ways rubyzip won't write.
  #
  # @param entries [Array<Hash>] The files, as `{ name:, data:, crc:, offset: }`. `crc` and `offset` override the CRC
  #   in both headers and the offset in the central directory.
  def write_raw_zip(file, entries)
    zip = "".b
    central_directory = "".b

    entries.each do |entry|
      name, data = entry.values_at(:name, :data)
      crc = entry.fetch(:crc) { Zlib.crc32(data) }
      offset = entry.fetch(:offset, zip.bytesize)

      zip << [0x04034b50, 20, 0, 0, 0, 33, crc, data.bytesize, data.bytesize, name.bytesize, 0].pack("VvvvvvVVVvv") << name.b << data
      central_directory << [0x02014b50, 0x031e, 20, 0, 0, 0, 33, crc, data.bytesize, data.bytesize, name.bytesize, 0, 0, 0, 0, 0o100644 << 16, offset].pack("VvvvvvvVVVvvvvvVV") << name.b
    end

    end_of_central_directory = [0x06054b50, 0, 0, entries.size, entries.size, central_directory.bytesize, zip.bytesize, 0].pack("VvvvvVVv")
    zip << central_directory << end_of_central_directory
    File.binwrite(file.path, zip)
  end
end
