require "test_helper"

class ExifToolTest < ActiveSupport::TestCase
  def exif_metadata(path)
    ExifTool.new(path).metadata
  end

  context "ExifTool" do
    context "#metadata" do
      should "accept a path or an open file" do
        File.open("test/files/jpg/test.jpg") do |file|
          assert_equal(500, ExifTool.new(file).metadata.width)
          assert_equal(ExifTool.new(file).metadata.to_h, exif_metadata("test/files/jpg/test.jpg").to_h)
        end
      end

      should "not include the path or other details of the file on disk" do
        assert_empty(exif_metadata("test/files/jpg/test.jpg").keys.grep(/SourceFile|System:/))
      end

      should "replace the largest values, then drop the largest keys, until the metadata fits in the max size" do
        exiftool = ExifTool.new("test/files/jpg/test-exif-small.jpg")
        original = exiftool.metadata.to_h
        largest_key = original.max_by { |_key, value| value.to_json.bytesize }.first

        reduced = exiftool.metadata(max_size: original.to_json.bytesize - 1).to_h
        assert_equal("[OVERSIZED]", reduced[largest_key])
        assert_equal(original.except(largest_key), reduced.except(largest_key))

        tiny = exiftool.metadata(max_size: 100).to_h
        assert_operator(tiny.to_json.bytesize, :<=, 100)
      end
    end

    context "Metadata" do
      should "detect the file type" do
        assert_equal(:jpg, exif_metadata("test/files/jpg/test.jpg").file_ext)
        assert_equal(:png, exif_metadata("test/files/png/test.png").file_ext)
        assert_equal(:webp, exif_metadata("test/files/webp/test.webp").file_ext)
        assert_equal(:swf, exif_metadata("test/files/swf/compressed.swf").file_ext)
        assert_equal(:ugoira, exif_metadata("test/files/ugoira/ugoira.zip").file_ext)
      end

      should "detect animated PNGs" do
        assert_equal(true, exif_metadata("test/files/apng/normal.png").is_animated_png?)
        assert_equal(false, exif_metadata("test/files/apng/single_frame.png").is_animated_png?)
        assert_equal(false, exif_metadata("test/files/apng/not_apng.png").is_animated_png?)
        assert_equal(false, exif_metadata("test/files/webp/nyancat.webp").is_animated_png?)
      end

      should "return the number of frames in PNGs" do
        assert_equal(3, exif_metadata("test/files/apng/normal.png").frame_count)
        assert_equal(1, exif_metadata("test/files/apng/not_apng.png").frame_count)
        assert_nil(exif_metadata("test/files/jpg/test.jpg").frame_count)
      end

      should "treat animations that loop forever as repeating" do
        assert_equal(Float::INFINITY, exif_metadata("test/files/apng/normal.png").loop_count)
        assert_equal(Float::INFINITY, exif_metadata("test/files/webp/nyancat.webp").loop_count)
        assert_equal(false, exif_metadata("test/files/apng/normal.png").is_non_repeating_animation?)
        assert_equal(false, exif_metadata("test/files/webp/nyancat.webp").is_non_repeating_animation?)
      end

      should "not return a loop count for images that aren't animated" do
        assert_nil(exif_metadata("test/files/apng/not_apng.png").loop_count)
        assert_equal(false, exif_metadata("test/files/apng/not_apng.png").is_non_repeating_animation?)
      end
    end
  end
end
