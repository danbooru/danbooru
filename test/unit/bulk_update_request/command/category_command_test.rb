require "test_helper"

class CategoryCommandTest < ActiveSupport::TestCase
  setup do
    @admin = create(:admin_user)
    CurrentUser.user = @admin
  end

  teardown do
    CurrentUser.user = nil
  end

  context "the category command" do
    context "on creation" do
      should "not allow creating a tag with an invalid name" do
        assert_invalid_bur(
          script: "category hello_ -> artist",
          errors: ["Can't change the category of [[hello_]] to artist ('hello_' cannot end with an underscore)"],
        )
      end

      should "not allow changing a tag to an invalid category" do
        create(:tag, name: "foo")

        assert_invalid_bur(
          script: "category foo -> bar",
          errors: ["Can't change the category of [[foo]] to bar (bar is not a valid category)"],
        )
      end

      should "not allow changing a tag to its own category" do
        create(:tag, name: "touhou", category: Tag.categories.copyright)

        assert_invalid_bur(
          script: "category touhou -> copyright",
          errors: ["Can't change the category of [[touhou]] to copyright ([[touhou]] is already in that category)"],
        )
      end

      should "not allow changing an artist tag's category" do
        @tag = create(:tag, name: "noizave", category: Tag.categories.artist)
        create(:artist, name: @tag.name)

        assert_invalid_bur(
          script: "category noizave -> general",
          errors: ["Can't change the category of [[noizave]] to general ([[noizave]] has an artist entry)"],
        )
      end

      should "not allow creating a non-artist tag for a name with an artist entry" do
        create(:artist, name: "noizave")
        Tag.where(name: "noizave").delete_all

        assert_invalid_bur(
          script: "category noizave -> character",
          errors: ["Can't change the category of [[noizave]] to character ([[noizave]] has an artist entry)"],
        )
      end
    end

    context "on approval" do
      should "create the tag if it doesn't exist" do
        create_bur!("category hello -> character", @admin)

        assert_equal(true, Tag.find_by_name("hello").character?)
      end

      should "let later lines use the new tag's category" do
        create(:tag, name: "aaa")
        create_bur!("category bbb -> character\nalias aaa -> bbb", @admin)

        assert_equal(true, Tag.find_by_name("aaa").character?)
        assert_equal(true, Tag.find_by_name("bbb").character?)
      end

      should "change the tag's category" do
        @tag = create(:tag, name: "hello")
        @bur = create_bur!("category hello -> artist", @admin)

        assert_equal(true, @bur.valid?)
        assert_equal(true, @tag.reload.artist?)
      end

      should "change the category of a large tag" do
        @tag = create(:tag, name: "hello", post_count: 5000)
        create_bur!("category hello -> character", @admin)

        assert_equal(true, @tag.reload.character?)
      end

      should "update the tag category counts for all posts with the tag" do
        post1 = create(:post, tag_string: "chen")
        post2 = create(:post, tag_string: "chen")

        assert_equal(1, post1.tag_count_general)
        assert_equal(0, post1.tag_count_character)
        assert_equal(1, post2.tag_count_general)
        assert_equal(0, post2.tag_count_character)

        create_bur!("category chen -> character", @admin)
        post1.reload
        post2.reload

        assert_equal(0, post1.tag_count_general)
        assert_equal(1, post1.tag_count_character)
        assert_equal(0, post2.tag_count_general)
        assert_equal(1, post2.tag_count_character)
      end
    end
  end
end
