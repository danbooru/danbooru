module MediaFileTestHelper
  extend ActiveSupport::Concern

  class_methods do
    # Test a known bug. The test runs the block, skips while the block fails, and fails once it passes, so that whoever
    # fixes the bug knows to turn it into a normal test.
    #
    # When we don't know the right values for after the fix, assert that the values aren't the current wrong ones,
    # e.g. `assert_not_equal(["<wrong pixel hash>", nil], [pixel_hash, preview_summary(...)])`, and use `:known_bug`
    # for the file in `should_have_pixel_hashes` and `should_generate_previews`. The test then fails whenever any of
    # them change, so whoever changes them can check whether the new values are right.
    #
    # @rbs name: String -- what the test should do once the bug is fixed, ending with the issue, e.g. "parse
    #   QuickTime MP4s as videos (#6967)"
    def should_when_fixed(name, &block)
      should name do
        instance_exec(&block)
      rescue Minitest::Assertion, StandardError => e
        skip("known bug: #{e.class}: #{e.message.to_s.lines.first}")
      else
        flunk("this known bug's test passes now: if the bug is fixed and the new values are right, change " \
              "`should_when_fixed` to `should` and test the new values")
      end
    end
  end

  # Test thumbnail generation: assert that the preview generated for every file in test/files/<file_type> stays the
  # same across dependency updates, or nil for files that are expected to fail to generate a preview at all.
  #
  # This helps us discover changes to thumbnail generation early.
  #
  # `hashes` must cover every file in test/files/<file_type>; this is checked so that new fixture files don't
  # silently go untested. If a file is missing, the failure message prints a ready-to-paste line for it.
  #
  # @rbs file_type: String -- the directory under test/files/ to glob (e.g. "png", "mp4")
  # @rbs format: Symbol -- :jpeg to test 150x150 JPEG previews, or :webp to test 720x720 WebP previews. These use
  #   different encoders, with the same settings as the thumbnails in `MediaAsset::Variant#convert_file`.
  # @rbs **hashes: ([Integer, Integer, String] | :known_bug)? -- a map of file name to [width, height, pixel hash], nil
  #   if the file is expected to fail to generate a preview, or :known_bug if a `should_when_fixed` test checks it
  #   instead
  def should_generate_previews(file_type, format: :jpeg, **hashes)
    max_width, max_height, options = preview_settings(format)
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
      next if expected == :known_bug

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
  # @rbs file_type: String -- the directory under test/files/ to glob (e.g. "png", "jpg")
  # @rbs **hashes: String | :known_bug -- a map of file name to pixel hash, or :known_bug if a
  #   `should_when_fixed` test checks it instead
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
      next if hash == :known_bug

      assert_equal(hash, MediaFile.open(file_name, &:pixel_hash), "On file: #{file_name}\nDefined at: #{call_location}")
    end
  end

  # Assert the pixel hash of an image saved by libvips when the test runs. The image is 600x400, unless `size` makes it
  # bigger to test decoders that hold the whole image in memory, or that work differently on big images. PNGs are saved
  # uncompressed and WebPs with the least effort unless the options say otherwise, because compressing big images is
  # slow.
  #
  # @rbs hash: String -- the expected pixel hash
  # @rbs ext: String -- the file extension, which picks the libvips saver (e.g. "png")
  # @rbs name: String -- the image to save (see `generated_test_image`)
  # @rbs size: [Integer, Integer] -- the width and height of the image
  # @rbs **options: untyped -- the libvips saver options
  def assert_generated_pixel_hash(hash, ext, name, size: [600, 400], **options)
    defaults = { "png" => { compression: 0 }, "webp" => { effort: 0 }}.fetch(ext, {})

    Tempfile.create(["test", ".#{ext}"]) do |file|
      generated_test_image(name, *size).write_to_file(file.path, **defaults, **options)
      assert_equal(hash, MediaFile.open(file.path, &:pixel_hash), "On #{size.join("x")} #{name} #{ext} saved with #{options}")
    end
  end

  # Open a file with the given contents, such as a test file that's been truncated or corrupted when the test runs.
  #
  # @rbs data: String -- the file's contents
  # @rbs &block: (MediaFile file) -> untyped -- given the file
  # @rbs return: untyped -- the block's result
  def with_media_file(data, &block)
    Tempfile.create("test", binmode: true) do |file|
      file.write(data)
      file.flush
      MediaFile.open(file.path, &block)
    end
  end

  # @rbs name: String -- "grey", "grey-alpha", "rgb", "rgba", "cmyk", or "rotated" (RGB with EXIF orientation 6)
  # @rbs return: Vips::Image -- an image that's different in every row and column, so the hash changes if any of them
  #   are swapped or lost. The alpha is never 0, so encoders can't throw away the colors under it.
  def generated_test_image(name, width, height)
    xy = Vips::Image.xyz(width, height)
    x = xy[0]
    y = xy[1]
    rgb = Vips::Image.bandjoin([x % 256, y % 256, (x + y) / 64 % 256]).cast(:uchar).copy(interpretation: :srgb)
    grey = rgb.colourspace(:b_w)
    alpha = ((y / 16 % 255) + 1).cast(:uchar)

    case name
    in "grey" then grey
    in "grey-alpha" then grey.bandjoin(alpha)
    in "rgb" then rgb
    in "rgba" then rgb.bandjoin(alpha)
    in "cmyk" then rgb.colourspace(:cmyk)
    in "rotated" then rgb.mutate { it.set_type!(GObject::GINT_TYPE, "orientation", 6) }
    end
  end

  # @rbs return: [Integer, Integer, Hash[untyped, untyped]] -- the max width, max height, and options for previews in
  #   the given format
  def preview_settings(format)
    case format
    in :jpeg then [150, 150, { format: :jpeg, quality: 85 }]
    in :webp then [720, 720, { format: :webp, quality: 75 }]
    end
  end

  # @rbs return: [Integer, Integer, String]? -- the [width, height, pixel hash] of the file's preview in the given
  #   format (see `should_generate_previews`), or nil if it has no preview
  def preview_summary(file_name, format:)
    max_width, max_height, options = preview_settings(format)
    preview = generate_preview(file_name, max_width, max_height, **options)
    preview && [*preview.dimensions, preview.pixel_hash]
  ensure
    preview&.close
  end

  # @rbs return: MediaFile? -- the preview of the file, or nil if generating a preview isn't supported or fails
  def generate_preview(file_name, max_width, max_height, **options)
    MediaFile.open(file_name) do |file|
      file.preview(max_width, max_height, **options)
    rescue NotImplementedError
      nil
    end
  end

  # @rbs return: String -- a hash literal line (e.g. `"test/files/png/foo.png" => [16, 16, "abc123"],`) suitable for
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
  # @rbs entries: Array[Hash[untyped, untyped]] -- The files, as `{ name:, data:, crc:, offset: }`. `crc` and `offset`
  #   override the CRC in both headers and the offset in the central directory.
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
