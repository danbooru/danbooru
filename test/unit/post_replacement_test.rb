require "test_helper"

class PostReplacementTest < ActiveSupport::TestCase
  context "PostReplacement" do
    context "during validation" do
      subject { build(:post_replacement) }

      should validate_length_of(:replacement_url).is_at_most(2000)

      should "not allow files with filenames that aren't valid UTF-8" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg", original_filename: "a\xFF.jpg".b)
        replacement = build(:post_replacement, replacement_file: file)

        assert_equal(false, replacement.valid?)
        assert_equal(["'a�.jpg' isn't a valid filename (filenames must be UTF-8)"], replacement.errors[:base])
      end

      should "not allow files with filenames that contain NUL bytes" do
        file = Rack::Test::UploadedFile.new("test/files/jpg/test.jpg")
        file.stubs(:original_filename).returns("a\0b.jpg")
        replacement = build(:post_replacement, replacement_file: file)

        assert_equal(false, replacement.valid?)
        assert_equal(["'a�b.jpg' isn't a valid filename (filenames can't contain control characters)"], replacement.errors[:base])
      end

      should "not allow replacement files that aren't files" do
        replacement = build(:post_replacement, replacement_file: "foo")

        assert_equal(false, replacement.valid?)
        assert_equal(["must be a file"], replacement.errors[:replacement_file])
      end

      should "allow replacements without a file" do
        replacement = build(:post_replacement, replacement_file: nil, replacement_url: "https://example.com/image.jpg")

        assert_equal(true, replacement.valid?)
      end
    end
  end
end
